// WindowOverviewService.swift — 设置页「Fractal Windows」的真实数据源。
//
// CGWindowListCopyWindowInfo 是公开 API。枚举真实窗口、显示所属 App 与尺寸，
// 并可用 NSWorkspace 激活窗口所属 App。不复制 Sapphire 的私有平铺引擎。
// 与 Lantern 同名服务同源，移植为独立 ObservableObject（不占 AppFeature 开关）。

import AppKit
import Combine
import Foundation

final class WindowOverviewService: ObservableObject {

    static let shared = WindowOverviewService()

    struct WindowItem: Identifiable, Hashable {
        let id: Int
        let owner: String
        let title: String
        let width: Int
        let height: Int
        let layer: Int

        var sizeLabel: String { "\(width) × \(height)" }
    }

    @Published private(set) var windows: [WindowItem] = []
    @Published private(set) var lastRefresh = Date()

    private init() {}

    /// 计入「真实窗口」的最小边长（跳过菜单栏图标、助手小窗）。
    var minSize: Int {
        get { UserDefaults.standard.object(forKey: "notchisle.windowOverview.minSize") as? Int ?? 180 }
        set {
            UserDefaults.standard.set(newValue, forKey: "notchisle.windowOverview.minSize")
            objectWillChange.send()
        }
    }

    // MARK: - Enumerate real windows

    func refresh() {
        let list = CGWindowListCopyWindowInfo(
            [.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID
        ) as? [[String: Any]] ?? []
        let minimum = minSize
        let items: [WindowItem] = list.compactMap { info in
            guard let id = info[kCGWindowNumber as String] as? Int,
                  let bounds = info[kCGWindowBounds as String] as? [String: Any],
                  let width = bounds["Width"] as? Int, let height = bounds["Height"] as? Int,
                  width >= minimum, height >= minimum else { return nil }
            let owner = info[kCGWindowOwnerName as String] as? String ?? "未知"
            let title = info[kCGWindowName as String] as? String ?? ""
            let layer = info[kCGWindowLayer as String] as? Int ?? 0
            guard layer == 0 else { return nil } // 只列普通窗口层，排除 self 覆盖层
            return WindowItem(id: id, owner: owner, title: title,
                              width: width, height: height, layer: layer)
        }
        .sorted { $0.owner < $1.owner || ($0.owner == $1.owner && $0.id < $1.id) }

        windows = items
        lastRefresh = Date()
    }

    var totalCount: Int { windows.count }
    var appCount: Int { Set(windows.map(\.owner)).count }

    func activate(_ item: WindowItem) {
        let apps = NSWorkspace.shared.runningApplications.filter { $0.localizedName == item.owner }
        let app = apps.first ?? NSWorkspace.shared.runningApplications.first { a in
            item.owner.contains(a.localizedName ?? "__none__")
        }
        app?.activate(options: [.activateAllWindows])
    }
}
