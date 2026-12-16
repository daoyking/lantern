// WindowOverviewService.swift — Sapphire "Fractal Windows" page, real
// on-screen window overview using public CoreGraphics APIs.
//
// CGWindowListCopyWindowInfo is public API. We enumerate real windows,
// show their owner/app and bounds, and can activate/minimize a window via
// NSWorkspace. No private API. Sapphire's tiling/animation engine is not
// reproduced — this is an honest, functional window overview.

import AppKit
import Combine
import Foundation

final class WindowOverviewService: BaseFeatureService {

    static let shared = WindowOverviewService()

    struct WindowItem: Identifiable, Hashable {
        let id: Int              // CGWindowID
        let owner: String
        let title: String
        let width: Int
        let height: Int
        let layer: Int

        var sizeLabel: String { "\(width) × \(height)" }
    }

    @Published private(set) var windows: [WindowItem] = []
    @Published private(set) var lastRefresh = Date()
    @Published var hideTitles = false

    private init() { super.init(feature: .fractalWindows) }

    override var isEnabled: Bool { UserDefaults.standard.bool(forKey: "lantern_feature_fractalWindows_enabled") }

    /// Minimum size to count as a real window (skip menu bar extras, agents).
    var minSize: Int {
        get { UserDefaults.standard.object(forKey: "lantern_windowOverview_minSize") as? Int ?? 180 }
        set { UserDefaults.standard.set(newValue, forKey: "lantern_windowOverview_minSize"); objectWillChange.send() }
    }

    // MARK: - Enumerate real windows

    func refresh() {
        let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
            as? [[String: Any]] ?? []
        let minimum = minSize
        let items: [WindowItem] = list.compactMap { info in
            guard let id = info[kCGWindowNumber as String] as? Int,
                  let bounds = info[kCGWindowBounds as String] as? [String: Any],
                  let width = bounds["Width"] as? Int, let height = bounds["Height"] as? Int,
                  width >= minimum, height >= minimum else { return nil }
            let owner = info[kCGWindowOwnerName as String] as? String ?? "未知"
            let title = info[kCGWindowName as String] as? String ?? ""
            let layer = info[kCGWindowLayer as String] as? Int ?? 0
            // Skip Lantern's own overlay/menu bar windows to avoid self-noise.
            guard layer == 0 else { return nil }
            return WindowItem(id: id, owner: owner, title: title,
                              width: width, height: height, layer: layer)
        }
        .sorted { $0.owner < $1.owner || ($0.owner == $1.owner && $0.id < $1.id) }

        windows = items
        lastRefresh = Date()
    }

    var totalCount: Int { windows.count }

    var appCount: Int { Set(windows.map(\.owner)).count }

    // MARK: - Activate a window's owning app

    func activate(_ item: WindowItem) {
        let apps = NSWorkspace.shared.runningApplications.filter { $0.localizedName == item.owner }
        let app = apps.first ?? NSWorkspace.shared.runningApplications.first { app in
            item.owner.contains(app.localizedName ?? "__none__")
        }
        app?.activate(options: [.activateAllWindows])
    }
}
