// AppActivityService.swift — Sapphire "App Activities" page, real frontmost
// app activity log using NSWorkspace notifications (public API).
//
// Records which app came to the foreground and when. No private API, no
// keystroke logging, no screen capture, no upload. Only app name + time.

import AppKit
import Combine
import Foundation

final class AppActivityService: BaseFeatureService {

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
    @Published var isMonitoring = false

    private var observer: NSObjectProtocol?
    private let maxEntries = 100

    private init() { super.init(feature: .appActivities) }

    override var isEnabled: Bool { UserDefaults.standard.bool(forKey: "lantern_feature_appActivities_enabled") }

    // MARK: - Monitoring

    func setMonitoring(_ on: Bool) {
        guard on != isMonitoring else { return }
        isMonitoring = on
        let workspace = NSWorkspace.shared
        if on {
            observer = workspace.notificationCenter.addObserver(
                forName: NSWorkspace.didActivateApplicationNotification,
                object: nil, queue: .main
            ) { [weak self] note in
                guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else { return }
                self?.record(app)
            }
            if let front = workspace.frontmostApplication { record(front) }
        } else {
            if let observer = observer { workspace.notificationCenter.removeObserver(observer) }
            self.observer = nil
        }
    }

    private func record(_ app: NSRunningApplication) {
        let name = app.localizedName ?? app.bundleIdentifier ?? "未知 App"
        currentApp = name
        let entry = Activity(appName: name, bundleID: app.bundleIdentifier, start: Date())
        activities.insert(entry, at: 0)
        if activities.count > maxEntries { activities = Array(activities.prefix(maxEntries)) }
    }

    /// Distinct apps seen in the current session, with activation counts.
    var appBreakdown: [(name: String, count: Int)] {
        var counts: [String: Int] = [:]
        for a in activities { counts[a.appName, default: 0] += 1 }
        return counts.map { (name: $0.key, count: $0.value) }
            .sorted { $0.count > $1.count }
    }

    func clear() { activities = []; currentApp = "—" }
}
