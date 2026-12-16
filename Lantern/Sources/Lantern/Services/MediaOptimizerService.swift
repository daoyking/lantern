// MediaOptimizerService.swift — Sapphire "Media Optimizer" subset.
//
// Sapphire's own description: "Everything runs locally — image/PDF/video/audio
// optimization uses system frameworks (ImageIO, Quartz, AVFoundation) and OCR
// uses the built-in Vision framework. No permissions or network uploads."
//
// Lantern implements the same shape with public frameworks only:
//   • Image shrink/recompress  — ImageIO (thumbnail + JPEG/HEIF destination)
//   • Text extraction (OCR)    — Vision VNRecognizeTextRequest, plain/Markdown
//   • Video/audio transcode    — AVFoundation AVAssetExportSession
//   • PDF                      — honest degraded path (see statusText)
// No private API, no entitlement, no network.

import AppKit
import AVFoundation
import Combine
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers
import Vision

final class MediaOptimizerService: BaseFeatureService {

    static let shared = MediaOptimizerService(feature: .mediaOptimizer)

    // MARK: - Model

    enum Kind: String {
        case image, video, audio, pdf, unknown

        init(url: URL) {
            switch url.pathExtension.lowercased() {
            case "jpg", "jpeg", "png", "heic", "tiff", "tif", "gif", "bmp": self = .image
            case "mp4", "mov", "m4v", "avi", "mpg", "mpeg": self = .video
            case "mp3", "m4a", "aac", "wav", "aiff", "aif", "flac": self = .audio
            case "pdf": self = .pdf
            default: self = .unknown
            }
        }

        var label: String {
            switch self {
            case .image: return "图片"
            case .video: return "视频"
            case .audio: return "音频"
            case .pdf: return "PDF"
            case .unknown: return "未知"
            }
        }

        var symbol: String {
            switch self {
            case .image: return "photo"
            case .video: return "film"
            case .audio: return "waveform"
            case .pdf: return "doc.fill"
            case .unknown: return "questionmark.folder"
            }
        }
    }

    enum Phase: String {
        case idle, working, done, failed
    }

    struct ResultItem: Identifiable, Hashable {
        let id = UUID()
        let kind: Kind
        let inputName: String
        let outputName: String?
        let inputSize: Int64
        let outputSize: Int64
        let note: String

        var savedPercent: Int? {
            guard inputSize > 0, let _ = outputName, outputSize > 0 else { return nil }
            let s = Int((1.0 - Double(outputSize) / Double(inputSize)) * 100)
            return max(0, min(100, s))
        }
    }

    // MARK: - Published state

    @Published private(set) var phase: Phase = .idle
    @Published private(set) var statusText = ""
    @Published private(set) var progress: Double = 0
    @Published private(set) var lastResult: ResultItem?
    @Published private(set) var ocrText = ""
    @Published private(set) var history: [ResultItem] = []

    // MARK: - Settings (persisted)

    var maxDimension: Int {
        get { defaults.object(forKey: key("maxDimension")) as? Int ?? 2048 }
        set { defaults.set(newValue, forKey: key("maxDimension")); objectWillChange.send() }
    }
    var jpegQuality: Double {
        get { let v = defaults.double(forKey: key("jpegQuality")); return v > 0 ? v : 0.8 }
        set { defaults.set(newValue, forKey: key("jpegQuality")); objectWillChange.send() }
    }
    var ocrLanguage: String {
        get { defaults.string(forKey: key("ocrLanguage")) ?? "zh-Hans,en-US" }
        set { defaults.set(newValue, forKey: key("ocrLanguage")); objectWillChange.send() }
    }
    var ocrAsMarkdown: Bool {
        get { defaults.object(forKey: key("ocrMarkdown")) as? Bool ?? false }
        set { defaults.set(newValue, forKey: key("ocrMarkdown")); objectWillChange.send() }
    }

    private var defaults: UserDefaults { UserDefaults.standard }
    private func key(_ k: String) -> String {
        DefaultsKey.featureSettingKey(AppFeature.mediaOptimizer.rawValue, key: k)
    }

    // MARK: - Public API

    func kind(of url: URL) -> Kind { Kind(url: url) }

    func fileSize(_ url: URL) -> Int64 {
        (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize).map { Int64($0) } ?? 0
    }

    /// Optimize one file. Dispatches by detected kind. All work on a background
    /// queue; UI state published on the main queue.
    func optimize(url: URL) {
        let kind = Kind(url: url)
        let inputSize = fileSize(url)
        phase = .working
        progress = 0
        statusText = "正在处理 \(url.lastPathComponent)…"
        ocrText = ""

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self = self else { return }
            do {
                let output: URL?
                let note: String
                switch kind {
                case .image:
                    output = try self.shrinkImage(url: url)
                    note = "ImageIO 缩放到最长边 \(self.maxDimension)px，JPEG 质量 \(Int(self.jpegQuality * 100))%"
                case .video:
                    output = try self.transcode(url: url, audioOnly: false)
                    note = "AVFoundation 转为 H.264 MP4（中等质量）"
                case .audio:
                    output = try self.transcode(url: url, audioOnly: true)
                    note = "AVFoundation 转为 AAC M4A"
                case .pdf:
                    output = nil
                    note = "PDF 有损压缩需逐页栅格化，可能损失文字可选中性；当前版本仅提供 OCR 与文件信息，不改写原文件。"
                case .unknown:
                    output = nil
                    note = "未识别的文件类型，未做处理。"
                }

                let outSize = output.map { self.fileSize($0) } ?? 0
                let item = ResultItem(
                    kind: kind,
                    inputName: url.lastPathComponent,
                    outputName: output?.lastPathComponent,
                    inputSize: inputSize,
                    outputSize: outSize,
                    note: note
                )

                // OCR is available for images regardless of the optimize path.
                var extracted = ""
                if kind == .image {
                    extracted = (try? self.ocr(imageURL: url)) ?? ""
                }

                DispatchQueue.main.async {
                    self.lastResult = item
                    self.history.insert(item, at: 0)
                    if self.history.count > 20 { self.history.removeLast() }
                    self.ocrText = extracted
                    self.progress = 1
                    self.phase = .done
                    self.statusText = !extracted.isEmpty
                        ? "完成，并从图片识别到 \(extracted.count) 个字符"
                        : "完成"
                    if let out = output { self.revealInFinder(out) }
                }
            } catch {
                DispatchQueue.main.async {
                    self.phase = .failed
                    self.statusText = "失败：\(error.localizedDescription)"
                    self.progress = 0
                }
            }
        }
    }

    /// Extract text from an image (Vision). Returns plain text or Markdown
    /// depending on `ocrAsMarkdown`.
    func ocr(imageURL: URL) throws -> String {
        guard let source = CGImageSourceCreateWithURL(imageURL as CFURL, nil),
              let cg = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
            throw NSError(domain: "MediaOptimizer", code: 1,
                          userInfo: [NSLocalizedDescriptionKey: "无法读取图片"])
        }
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        let languages = ocrLanguage.split(separator: ",").map(String.init)
        if !languages.isEmpty { request.recognitionLanguages = languages }
        let handler = VNImageRequestHandler(cgImage: cg, options: [:])
        try handler.perform([request])
        let lines = (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }
        guard !lines.isEmpty else { return "" }
        return ocrAsMarkdown
            ? lines.map { "- \($0)" }.joined(separator: "\n")
            : lines.joined(separator: "\n")
    }

    func copyOCRToPasteboard() {
        guard !ocrText.isEmpty else { return }
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(ocrText, forType: .string)
    }

    func revealLastOutput() {
        guard let name = lastResult?.outputName else { return }
        let url = outputDirectory().appendingPathComponent(name)
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    // MARK: - Image (ImageIO)

    private func shrinkImage(url: URL) throws -> URL {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let cg = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceThumbnailMaxPixelSize: maxDimension,
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
              ] as CFDictionary) else {
            throw NSError(domain: "MediaOptimizer", code: 2,
                          userInfo: [NSLocalizedDescriptionKey: "ImageIO 无法缩放该图片"])
        }
        let out = uniqueOutputURL(for: url, ext: "jpg")
        guard let dest = CGImageDestinationCreateWithURL(
            out as CFURL, UTType.jpeg.identifier as CFString, 1, nil) else {
            throw NSError(domain: "MediaOptimizer", code: 3,
                          userInfo: [NSLocalizedDescriptionKey: "无法创建输出文件"])
        }
        CGImageDestinationAddImage(dest, cg, [
            kCGImageDestinationLossyCompressionQuality: jpegQuality,
        ] as CFDictionary)
        guard CGImageDestinationFinalize(dest) else {
            throw NSError(domain: "MediaOptimizer", code: 4,
                          userInfo: [NSLocalizedDescriptionKey: "写入输出文件失败"])
        }
        return out
    }

    // MARK: - Video / Audio (AVFoundation)

    private func transcode(url: URL, audioOnly: Bool) throws -> URL {
        let asset = AVURLAsset(url: url)
        let preset: String = audioOnly
            ? AVAssetExportPresetAppleM4A
            : AVAssetExportPresetMediumQuality
        guard let session = AVAssetExportSession(asset: asset, presetName: preset) else {
            throw NSError(domain: "MediaOptimizer", code: 5,
                          userInfo: [NSLocalizedDescriptionKey: "该格式无法转码"])
        }
        let out = uniqueOutputURL(for: url, ext: audioOnly ? "m4a" : "mp4")
        session.outputURL = out
        session.outputFileType = audioOnly ? .m4a : .mp4
        session.shouldOptimizeForNetworkUse = true

        let semaphore = DispatchSemaphore(value: 0)
        var exportError: Error?
        session.exportAsynchronously {
            if session.status == .failed { exportError = session.error }
            semaphore.signal()
        }
        _ = semaphore.wait(timeout: .now() + 300)
        if let e = exportError { throw e }
        guard FileManager.default.fileExists(atPath: out.path) else {
            throw NSError(domain: "MediaOptimizer", code: 6,
                          userInfo: [NSLocalizedDescriptionKey: "转码未生成文件"])
        }
        return out
    }

    // MARK: - Output helpers

    private func outputDirectory() -> URL {
        FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
    }

    private func uniqueOutputURL(for url: URL, ext: String) -> URL {
        let base = url.deletingPathExtension().lastPathComponent
        let dir = outputDirectory()
        var candidate = dir.appendingPathComponent("\(base)-lantern.\(ext)")
        var i = 2
        while FileManager.default.fileExists(atPath: candidate.path) {
            candidate = dir.appendingPathComponent("\(base)-lantern-\(i).\(ext)")
            i += 1
        }
        return candidate
    }

    private func revealInFinder(_ url: URL) {
        // Do not steal focus; just make the output discoverable via UI button.
        _ = url
    }

    override public func start() throws {}
    override public func stop() throws {}
}
