// SettingsWindowController.swift — 「设置」独立窗口
//
// Sapphire 的设置是独立窗口（950×949），不是弹出面板里的 sheet。
// 这里同样用 NSWindow 承载 SettingsWindowView，隐藏标题栏、保留红绿灯。

import AppKit
import SwiftUI

final class SettingsWindowController: NSWindowController {

    convenience init() {
        let root = SettingsWindowView()
        let hosting = NSHostingController(rootView: root)

        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: ShellMetrics.windowSize),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.title = L("ui.settings", "设置")
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.titlebarSeparatorStyle = .none
        window.isMovableByWindowBackground = true
        window.isReleasedWhenClosed = false
        window.minSize = ShellMetrics.minWindowSize
        window.backgroundColor = NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                ? NSColor(red: 0.043, green: 0.043, blue: 0.055, alpha: 1)
                : NSColor(red: 0.965, green: 0.965, blue: 0.973, alpha: 1)
        }
        window.contentViewController = hosting
        window.setContentSize(ShellMetrics.windowSize)
        window.center()

        self.init(window: window)
    }

    /// 显示窗口并置于最前；面板打开时先收起面板。
    func present() {
        AppDelegate.shared.hidePanel()
        guard let window else { return }
        window.makeKeyAndOrderFront(nil)
        window.orderFrontRegardless()
        NSApp.activate(ignoringOtherApps: true)
    }
}
