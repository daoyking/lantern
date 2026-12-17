import SwiftUI

@main
struct NotchIsleApp: App {

    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    var body: some Scene {
        // 不使用 WindowGroup，因为这是菜单栏 Agent。
        // 面板、设置窗口都由 AppDelegate 手动创建并管理。
        // Settings scene 仅用于承接系统「设置…」入口：直接显示真实设置界面，
        // 不再暴露任何占位/Phase 文案。
        Settings {
            SettingsWindowView()
        }
    }
}
