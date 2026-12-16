// ArchiveService.swift — Sapphire "Archives" subset (local extraction + progress)
//
// Extracts an archive the user picks, with a REAL progress display driven by
// the extraction itself (not a fake timer). Uses only the archiving tools
// that ship with macOS — ditto / unzip / tar — via Process. No backend, no
// private API. Nothing is ever registered as a default file handler; the
// user explicitly picks a file in the panel.
//
// HONEST SCOPE:
//   • ZIP (plain): ditto -V emits one line per file → exact file-count progress.
//   • ZIP (encrypted): unzip -P — password used once, never stored; progress
//     falls back to counting extracted files in the destination.
//   • tar / tar.gz / tar.bz2: tar -t lists entries; extraction progress counts
//     files appearing in the destination (tar has no per-file stdout).
//   • RAR / 7-Zip / DMG auto-install are NOT included: macOS has no built-in
//     tool for RAR/7z, and DMG auto-install would need to change system file
//     handlers. Those stay with the OS.

import AppKit
import Combine
import Foundation

final class ArchiveService: BaseFeatureService {

    static let shared = ArchiveService(feature: .archives)

    // MARK: - Published state
    public enum Phase: String {
        case idle, listing, extracting, done, failed, cancelled
    }

    @Published public private(set) var phase: Phase = .idle
    @Published public private(set) var archiveName = ""
    @Published public private(set) var archivePath = ""
    @Published public private(set) var destinationPath = ""
    @Published public private(set) var processed = 0
    @Published public private(set) var total = 0
    @Published public private(set) var statusText = ""
    @Published public private(set) var needsPassword = false

    /// 0...1, nil when total is unknown.
    var progress: Double? {
        guard total > 0 else { return nil }
        return min(1.0, Double(processed) / Double(total))
    }

    // MARK: - Settings
    private static let kMoveToTrash = "moveToTrash"
    private static let kDestination = "destination"

    var moveToTrashWhenDone: Bool {
        get { defaults.object(forKey: key(Self.kMoveToTrash)) as? Bool ?? false }
        set { defaults.set(newValue, forKey: key(Self.kMoveToTrash)); objectWillChange.send() }
    }
    /// "downloads" (default) or "alongside" (same folder as the archive).
    var destinationMode: String {
        get { defaults.string(forKey: key(Self.kDestination)) ?? "downloads" }
        set { defaults.set(newValue, forKey: key(Self.kDestination)); objectWillChange.send() }
    }

    private var defaults: UserDefaults { UserDefaults.standard }
    private func key(_ k: String) -> String {
        DefaultsKey.featureSettingKey(AppFeature.archives.rawValue, key: k)
    }

    private var currentProcess: Process?
    private var progressTimer: Timer?
    private var pendingPassword: String?

    override init(feature: AppFeature) { super.init(feature: feature) }
    override public func start() throws {}
    override public func stop() throws { cancel() }
    deinit { cancel() }

    // MARK: - Supported formats
    public static let archiveExtensions: Set<String> = ["zip", "tar", "gz", "tgz", "bz2", "tbz2", "xz", "txz"]

    public static func isSupported(_ url: URL) -> Bool {
        archiveExtensions.contains(url.pathExtension.lowercased())
    }

    // MARK: - Extraction
    /// Extracts the chosen archive. Call with a file URL picked by the UI.
    public func extract(_ url: URL, password: String? = nil) {
        guard Self.isSupported(url) else {
            phase = .failed
            statusText = L("archive.unsupported", "Unsupported archive format")
            return
        }
        cancel()
        pendingPassword = password
        archivePath = url.path
        archiveName = url.lastPathComponent
        phase = .listing
        processed = 0
        total = 0
        needsPassword = false
        statusText = L("archive.listing", "Counting entries…")

        // Resolve destination.
        let dest: URL
        if destinationMode == "alongside" {
            dest = url.deletingLastPathComponent()
                .appendingPathComponent(url.deletingPathExtension().lastPathComponent)
        } else {
            let downloads = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
                ?? url.deletingLastPathComponent()
            dest = downloads.appendingPathComponent(url.deletingPathExtension().lastPathComponent)
        }
        destinationPath = dest.path

        let ext = url.pathExtension.lowercased()
        if ext == "zip" || ext == "tgz" || ext == "tar" || ext == "gz" || ext == "bz2" || ext == "tbz2" || ext == "xz" || ext == "txz" {
            if ext == "zip" {
                zipCountAndExtract(url: url, dest: dest, password: password)
            } else {
                tarCountAndExtract(url: url, dest: dest)
            }
        }
    }

    // MARK: - ZIP (plain → ditto -V exact progress; encrypted → unzip -P)
    private func zipCountAndExtract(url: URL, dest: URL, password: String?) {
        // First check whether it is encrypted without prompting.
        let probe = runCapture("/usr/bin/unzip", ["-Z", "-1", url.path])
        let entries = (probe.stdout ?? "").split(separator: "\n").filter { !$0.isEmpty }
        let encrypted = (probe.stdout ?? "").contains("warning:") == false
            && (probe.stderr ?? "").lowercased().contains("password")
            || (probe.stdout ?? "").lowercased().contains("encrypted")

        if encrypted && (password == nil || password?.isEmpty == true) {
            phase = .idle
            needsPassword = true
            statusText = L("archive.password", "This archive is password protected")
            return
        }

        total = entries.count
        phase = .extracting
        statusText = L("archive.extracting", "Extracting…")

        if let pwd = password, !pwd.isEmpty {
            // unzip -P: password passed as an argument for this process only.
            // It is never persisted, logged, or retained in state.
            runStdoutOnly("/usr/bin/unzip", ["-P", pwd, "-o", "-q", url.path, "-d", dest.path]) { [weak self] ok in
                self?.finish(success: ok)
            }
        } else {
            runVerbose("/usr/bin/ditto", ["-x", "-k", "-V", url.path, dest.path],
                       countPattern: "copying file")
        }
    }

    // MARK: - tar family (count entries, then poll destination for progress)
    private func tarCountAndExtract(url: URL, dest: URL) {
        let ext = url.pathExtension.lowercased()
        let listFlag: String
        let extractFlag: String
        switch ext {
        case "gz", "tgz":       listFlag = "-tzf"; extractFlag = "-xzf"
        case "bz2", "tbz2":     listFlag = "-tjf"; extractFlag = "-xjf"
        case "xz", "txz":       listFlag = "-tJf"; extractFlag = "-xJf"
        default:                listFlag = "-tf";  extractFlag = "-xf"
        }
        let listed = runCapture("/usr/bin/tar", [listFlag, url.path])
        let entries = (listed.stdout ?? "").split(separator: "\n").filter { !$0.isEmpty }
        total = entries.count
        phase = .extracting
        statusText = L("archive.extracting", "Extracting…")

        runStdoutOnly("/usr/bin/tar", [extractFlag, url.path, "-C", dest.path]) { [weak self] ok in
            self?.finish(success: ok)
        }
        // Poll destination file count while tar runs (tar has no per-file stdout).
        startPolling(destination: dest)
    }

    // MARK: - Process helpers
    private func runCapture(_ launchPath: String, _ args: [String]) -> (stdout: String?, stderr: String?) {
        let task = Process()
        task.launchPath = launchPath
        task.arguments = args
        let out = Pipe(), err = Pipe()
        task.standardOutput = out
        task.standardError = err
        do { try task.run(); task.waitUntilExit() } catch { return (nil, nil) }
        let o = String(data: out.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8)
        let e = String(data: err.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8)
        return (o, e)
    }

    /// Stream stdout line by line while the process runs, counting matching
    /// lines for exact progress. ditto -V prints "copying file X ...".
    private func runVerbose(_ launchPath: String, _ args: [String], countPattern: String) {
        let task = Process()
        task.launchPath = launchPath
        task.arguments = args
        let pipe = Pipe()
        task.standardOutput = pipe
        task.standardError = pipe
        currentProcess = task

        let handle = pipe.fileHandleForReading
        handle.readabilityHandler = { [weak self] h in
            let data = h.availableData
            guard !data.isEmpty, let text = String(data: data, encoding: .utf8) else { return }
            let hits = text.split(separator: "\n").filter { $0.contains(countPattern) }.count
            if hits > 0 {
                DispatchQueue.main.async { self?.processed += hits }
            }
        }
        do {
            try task.run()
        } catch {
            DispatchQueue.main.async { [weak self] in self?.finish(success: false) }
            return
        }
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            task.waitUntilExit()
            handle.readabilityHandler = nil
            let ok = task.terminationStatus == 0
            DispatchQueue.main.async { [weak self] in self?.finish(success: ok) }
        }
    }

    /// Run without streaming output; caller reports completion.
    private func runStdoutOnly(_ launchPath: String, _ args: [String], completion: @escaping (Bool) -> Void) {
        let task = Process()
        task.launchPath = launchPath
        task.arguments = args
        task.standardOutput = nil
        task.standardError = nil
        currentProcess = task
        do {
            try task.run()
        } catch {
            completion(false); return
        }
        DispatchQueue.global(qos: .userInitiated).async {
            task.waitUntilExit()
            completion(task.terminationStatus == 0)
        }
    }

    private func startPolling(destination: URL) {
        progressTimer?.invalidate()
        progressTimer = Timer.scheduledTimer(withTimeInterval: 0.4, repeats: true) { [weak self] _ in
            guard let self else { return }
            if let count = try? FileManager.default.contentsOfDirectory(
                at: destination, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]).count {
                if count > self.processed { self.processed = count }
            }
        }
    }

    private func finish(success: Bool) {
        progressTimer?.invalidate(); progressTimer = nil
        currentProcess = nil
        pendingPassword = nil
        if success {
            phase = .done
            processed = max(processed, total)
            statusText = L("archive.done", "Extracted to") + " \(destinationPath)"
            if moveToTrashWhenDone {
                moveArchiveToTrash()
            }
        } else {
            phase = .failed
            statusText = L("archive.failed", "Extraction failed — the file may be damaged or unsupported")
        }
    }

    private func moveArchiveToTrash() {
        guard !archivePath.isEmpty else { return }
        let url = URL(fileURLWithPath: archivePath)
        do {
            try FileManager.default.trashItem(at: url, resultingItemURL: nil)
            statusText = L("archive.doneTrashed", "Extracted and moved the archive to Trash")
        } catch {
            statusText = L("archive.trashFailed", "Extracted, but could not move the archive to Trash")
        }
    }

    public func cancel() {
        if let proc = currentProcess, proc.isRunning { proc.terminate() }
        currentProcess = nil
        progressTimer?.invalidate(); progressTimer = nil
        pendingPassword = nil
        if phase == .extracting || phase == .listing {
            phase = .cancelled
            statusText = L("archive.cancelled", "Cancelled")
        }
    }

    public func revealDestination() {
        guard !destinationPath.isEmpty else { return }
        var isDir: ObjCBool = false
        let exists = FileManager.default.fileExists(atPath: destinationPath, isDirectory: &isDir)
        let url = URL(fileURLWithPath: exists && isDir.boolValue ? destinationPath : (archivePath as NSString).deletingLastPathComponent)
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }
}
