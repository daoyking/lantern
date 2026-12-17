// AppActivityService.swift — 设置页「App 活动」的真实数据源。
//
// 用 NSWorkspace.didActivateApplicationNotification（公开 API）记录前台 App
// 切换：只记 App 名称与时间，不记按键、不截屏、不上传。面板关闭即停止观察。
// 与 Lantern 同名服务同源，移植到 NotchIsle 的独立数据源（不占 AppFeature 开关）。

import AppKit
import Combine
import Foundation

final class AppActivityService: ObservableObject {

    static let shared = AppActivityService()

    struct Activity: Identifiable, Hashable {
        let id = UUID()
        let appName: String
        let bundleID: String?
        let start: Date

        var timeLabel: String {
            let f = DateFormatter()
            f.dateFormat = "HH:mm:ss"
            return f.string(from: start)
        }
    }

    @Published private(set) var activities: [Activity] = []
    @Published private(set) var currentApp: String = "—"
    @Published private(set) var isMonitoring = false

    private var observer: NSObjectProtocol?
    private let maxEntries = 100

    private init() {}

    deinit { stopMonitoring() }

    // MARK: - Monitoring

    func startMonitoring() {
        guard !isMonitoring else { return }
        isMonitoring = true
        let workspace = NSWorkspace.shared
        observer = workspace.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil, queue: .main
        ) { [weak self] note in
            guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey]
                    as? NSRunningApplication else { return }
            self?.record(app)
        }
        if let front = workspace.frontmostApplication { record(front) }
    }

    func stopMonitoring() {
        guard isMonitoring else { return }
        if let observer = observer {
            NSWorkspace.shared.notificationCenter.removeObserver(observer)
        }
        observer = nil
        isMonitoring = false
    }

    private func record(_ app: NSRunningApplication) {
        let name = app.localizedName ?? app.bundleIdentifier ?? "未知 App"
        currentApp = name
        let entry = Activity(appName: name, bundleID: app.bundleIdentifier, start: Date())
        activities.insert(entry, at: 0)
        if activities.count > maxEntries {
            activities = Array(activities.prefix(maxEntries))
        }
    }

    /// 当前会话出现过的不同 App 及激活次数，按次数降序。
    var appBreakdown: [(name: String, count: Int)] {
        var counts: [String: Int] = [:]
        for a in activities { counts[a.appName, default: 0] += 1 }
        return counts.map { (name: $0.key, count: $0.value) }
            .sorted { $0.count > $1.count }
    }

    func clear() {
        activities = []
        currentApp = "—"
    }
}
