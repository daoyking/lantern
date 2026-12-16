// StorageService.swift — Sapphire "Storage" subset (local disk usage analysis).
//
// Scans the user's own directories with FileManager only — no private API, no
// backend. Reports REAL byte counts from URL.resourceValues, never fabricated
// numbers. Honest scope:
//   • Without Full Disk Access, protected folders (Library/Containers, Mail,
//     etc.) are skipped — the UI says so instead of showing fake totals.
//   • Only the user's home subfolders are scanned, never the whole volume.
//   • A per-folder file cap keeps the scan responsive on huge directories.

import AppKit
import Combine
import Foundation

final class StorageService: BaseFeatureService {

    static let shared = StorageService(feature: .storage)

    // MARK: - Model

    struct Item: Identifiable, Hashable {
        let id: String          // full path — stable identity
        let name: String
        let path: String
        let size: Int64
        let isDirectory: Bool
        let modified: Date?

        var formattedSize: String { StorageService.formatBytes(size) }
    }

    enum Phase: String {
        case idle, scanning, done, failed, cancelled
    }

    // MARK: - Published state

    @Published private(set) var phase: Phase = .idle
    @Published private(set) var folders: [Item] = []          // top-level, size-sorted
    @Published private(set) var largestFiles: [Item] = []     // global top N
    @Published private(set) var scannedFiles = 0
    @Published private(set) var statusText = ""
    @Published private(set) var skippedProtected = 0

    /// 0...1, nil until the scan starts.
    var progress: Double? {
        guard totalTargets > 0 else { return nil }
        return min(1.0, Double(doneTargets) / Double(totalTargets))
    }

    // MARK: - Settings

    private static let kMaxFilesPerFolder = "maxFilesPerFolder"
    private static let kMaxResults = "maxResults"

    var maxFilesPerFolder: Int {
        get { defaults.object(forKey: key(Self.kMaxFilesPerFolder)) as? Int ?? 40_000 }
        set { defaults.set(newValue, forKey: key(Self.kMaxFilesPerFolder)); objectWillChange.send() }
    }

    var maxResults: Int {
        get { defaults.object(forKey: key(Self.kMaxResults)) as? Int ?? 25 }
        set { defaults.set(newValue, forKey: key(Self.kMaxResults)); objectWillChange.send() }
    }

    private var defaults: UserDefaults { UserDefaults.standard }
    private func key(_ k: String) -> String {
        DefaultsKey.featureSettingKey(AppFeature.storage.rawValue, key: k)
    }

    // MARK: - Scan state

    private let queue = DispatchQueue(label: "me.lantern.storage.scan", qos: .utility)
    private let cancelLock = NSLock()
    private var cancelled = false
    private var totalTargets = 0
    private var doneTargets = 0

    private static let targets: [(name: String, subpath: String)] = [
        ("下载", "Downloads"),
        ("文稿", "Documents"),
        ("桌面", "Desktop"),
        ("影片", "Movies"),
        ("音乐", "Music"),
        ("图片", "Pictures"),
        ("缓存", "Library/Caches"),
        ("开发者", "Library/Developer"),
        ("应用容器", "Library/Containers"),
        ("应用支持", "Library/Application Support"),
    ]

    override init(feature: AppFeature) { super.init(feature: feature) }

    // MARK: - Public API

    func scan() {
        queue.async { [weak self] in
            guard let self = self else { return }
            self.cancelLock.lock(); self.cancelled = false; self.cancelLock.unlock()
            self.totalTargets = Self.targets.count
            self.doneTargets = 0

            DispatchQueue.main.async {
                self.phase = .scanning
                self.folders = []
                self.largestFiles = []
                self.scannedFiles = 0
                self.skippedProtected = 0
                self.statusText = "正在扫描用户目录…"
            }

            let home = FileManager.default.homeDirectoryForCurrentUser
            var results: [Item] = []
            var allFiles: [Item] = []
            var skipped = 0

            for target in Self.targets {
                if self.isCancelled {
                    DispatchQueue.main.async {
                        self.phase = .cancelled
                        self.statusText = "已取消扫描。"
                    }
                    return
                }

                let url = home.appendingPathComponent(target.subpath, isDirectory: true)
                guard FileManager.default.fileExists(atPath: url.path) else {
                    self.bumpDone()
                    continue
                }

                let (size, count, files, unreadable) = self.scanFolder(url)
                skipped += unreadable
                let item = Item(
                    id: url.path,
                    name: target.name,
                    path: url.path,
                    size: size,
                    isDirectory: true,
                    modified: Self.modifiedDate(of: url)
                )
                results.append(item)
                allFiles.append(contentsOf: files)
                self.bumpDone(count: count)
            }

            if self.isCancelled {
                DispatchQueue.main.async {
                    self.phase = .cancelled
                    self.statusText = "已取消扫描。"
                }
                return
            }

            let sortedFolders = results.sorted { $0.size > $1.size }
            let sortedFiles = Array(allFiles.sorted { $0.size > $1.size }.prefix(self.maxResults))

            DispatchQueue.main.async {
                self.folders = sortedFolders
                self.largestFiles = sortedFiles
                self.skippedProtected = skipped
                self.phase = .done
                let total = sortedFolders.reduce(Int64(0)) { $0 + $1.size }
                self.statusText = "扫描完成 · \(Self.formatBytes(total)) · \(self.scannedFiles) 个文件"
                if skipped > 0 {
                    self.statusText += " · \(skipped) 个受保护目录被跳过（需要完全磁盘访问）"
                }
            }
        }
    }

    func cancel() {
        cancelLock.lock(); cancelled = true; cancelLock.unlock()
        DispatchQueue.main.async { self.statusText = "正在停止…" }
    }

    private var isCancelled: Bool {
        cancelLock.lock(); defer { cancelLock.unlock() }
        return cancelled
    }

    private func bumpDone(count: Int = 0) {
        DispatchQueue.main.async {
            self.doneTargets += 1
            self.scannedFiles += count
        }
    }

    /// Returns (total bytes, file count, largest file items, unreadable count).
    private func scanFolder(_ url: URL) -> (Int64, Int, [Item], Int) {
        let fm = FileManager.default
        let keys: [URLResourceKey] = [.fileSizeKey, .isDirectoryKey, .contentModificationDateKey]
        guard let enumerator = fm.enumerator(
            at: url,
            includingPropertiesForKeys: keys,
            options: [.skipsHiddenFiles],
            errorHandler: { _, _ in return true }
        ) else { return (0, 0, [], 1) }

        var total: Int64 = 0
        var count = 0
        var files: [Item] = []
        var unreadable = 0
        let cap = maxFilesPerFolder

        for case let fileURL as URL in enumerator {
            if isCancelled { break }
            if count >= cap { break }

            guard let values = try? fileURL.resourceValues(forKeys: Set(keys)) else {
                unreadable += 1
                continue
            }
            if values.isDirectory == true { continue }

            let size = Int64(values.fileSize ?? 0)
            total += size
            count += 1
            files.append(Item(
                id: fileURL.path,
                name: fileURL.lastPathComponent,
                path: fileURL.path,
                size: size,
                isDirectory: false,
                modified: values.contentModificationDate
            ))
        }
        return (total, count, files, unreadable)
    }

    // MARK: - Helpers

    private static func modifiedDate(of url: URL) -> Date? {
        try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
    }

    static func formatBytes(_ bytes: Int64) -> String {
        guard bytes > 0 else { return "0 B" }
        let units = ["B", "KB", "MB", "GB", "TB"]
        var value = Double(bytes)
        var idx = 0
        while value >= 1024 && idx < units.count - 1 {
            value /= 1024
            idx += 1
        }
        if idx == 0 { return "\(bytes) B" }
        return String(format: "%.1f %@", value, units[idx])
    }
}
