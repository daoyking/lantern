// MirrorService.swift — Sapphire "Mirror" page, real camera preview.
//
// Uses AVFoundation's public AVCaptureSession only — the same framework
// Sapphire uses. No private API, no upload. Frames stay on this Mac.
// Permission state is reported honestly; denied/unavailable never fakes
// a preview.

import AppKit
import AVFoundation
import Combine
import Foundation

final class MirrorService: BaseFeatureService {

    static let shared = MirrorService()

    // MARK: - Published state

    @Published private(set) var authorization: AVAuthorizationStatus = AVCaptureDevice.authorizationStatus(for: .video)
    @Published private(set) var isRunning = false
    @Published private(set) var lastError: String?
    @Published private(set) var photoCount = 0

    /// The preview layer is created by the UI and attached to the session.
    let session = AVCaptureSession()
    private let photoOutput = AVCapturePhotoOutput()
    private let photoDelegate = PhotoCaptureDelegate()
    private var camera: AVCaptureDevice?

    private init() { super.init(feature: .mirror) }

    override var isEnabled: Bool { UserDefaults.standard.bool(forKey: "lantern_feature_mirror_enabled") }

    // MARK: - Permission

    func refreshAuthorization() {
        authorization = AVCaptureDevice.authorizationStatus(for: .video)
    }

    func requestAccess() {
        AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
            DispatchQueue.main.async { self?.refreshAuthorization() }
            _ = granted
        }
    }

    var statusText: String {
        switch authorization {
        case .authorized: return "摄像头已授权"
        case .denied, .restricted: return "摄像头被拒绝 — 请在系统设置中授权"
        case .notDetermined: return "尚未请求摄像头权限"
        @unknown default: return "未知摄像头状态"
        }
    }

    // MARK: - FeatureService lifecycle (protocol conformance)

    override func start() throws { startCapture() }
    override func stop() throws { stopCapture() }

    // MARK: - Capture lifecycle

    func startCapture() {
        guard !isRunning else { return }
        guard authorization == .authorized else {
            lastError = "摄像头未授权"
            return
        }
        guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front)
                ?? AVCaptureDevice.default(for: .video) else {
            lastError = "未找到可用摄像头"
            return
        }
        camera = device
        session.beginConfiguration()
        session.sessionPreset = .medium
        // Remove any stale inputs so repeated start() is safe.
        session.inputs.forEach { session.removeInput($0) }
        do {
            let input = try AVCaptureDeviceInput(device: device)
            guard session.canAddInput(input) else { throw MirrorError.cannotAddInput }
            session.addInput(input)
            if session.canAddOutput(photoOutput) { session.addOutput(photoOutput) }
        } catch {
            lastError = "摄像头打开失败：\(error.localizedDescription)"
            session.commitConfiguration()
            return
        }
        session.commitConfiguration()
        isRunning = true
        lastError = nil
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            self?.session.startRunning()
        }
    }

    func stopCapture() {
        guard isRunning else { return }
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            self?.session.stopRunning()
        }
        isRunning = false
    }

    func toggle() { isRunning ? stopCapture() : startCapture() }

    // MARK: - Photo capture

    func capturePhoto() {
        guard isRunning else { return }
        let settings = AVCapturePhotoSettings()
        photoDelegate.onPhoto = { [weak self] data in self?.save(data) }
        photoDelegate.onError = { [weak self] msg in
            DispatchQueue.main.async { self?.lastError = msg }
        }
        photoOutput.capturePhoto(with: settings, delegate: photoDelegate)
    }

    private func save(_ data: Data) {
        let downloads = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd-HHmmss"
        var url = downloads.appendingPathComponent("Lantern-Mirror-\(formatter.string(from: Date())).jpg")
        var suffix = 1
        while FileManager.default.fileExists(atPath: url.path) {
            url = downloads.appendingPathComponent("Lantern-Mirror-\(formatter.string(from: Date()))-\(suffix).jpg")
            suffix += 1
        }
        do {
            try data.write(to: url)
            DispatchQueue.main.async { self.photoCount += 1 }
        } catch {
            DispatchQueue.main.async { self.lastError = "保存失败：\(error.localizedDescription)" }
        }
    }

    enum MirrorError: LocalizedError {
        case cannotAddInput
        var errorDescription: String? { "无法添加摄像头输入" }
    }
}

// MARK: - Photo delegate (separate NSObject — BaseFeatureService isn't one)

private final class PhotoCaptureDelegate: NSObject, AVCapturePhotoCaptureDelegate {
    var onPhoto: ((Data) -> Void)?
    var onError: ((String) -> Void)?

    func photoOutput(_ output: AVCapturePhotoOutput,
                     didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        if let error = error {
            onError?("拍照失败：\(error.localizedDescription)")
            return
        }
        guard let data = photo.fileDataRepresentation() else { return }
        onPhoto?(data)
    }
}
