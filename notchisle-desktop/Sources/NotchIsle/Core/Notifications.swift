// Notifications.swift — 全局通知名（Core 层共享，测试与 app 目标都编译）
//
// 之前这些名字定义在 UI/MenuPanelView.swift 里，但测试 harness 的
// 源文件集不含该文件，刘海视图引用 .notchisleOpenSettings 时测试目标
// 编译失败。挪进 Core 后两侧共用。

import Foundation

extension Notification.Name {
    /// Posted when the panel's close button / Esc is pressed; AppDelegate
    /// listens and calls hidePanel().
    static let lanternClosePanel = Notification.Name("lanternClosePanel")
    /// 打开独立设置窗口（刘海齿轮、菜单面板、快捷键共用）。
    static let notchisleOpenSettings = Notification.Name("notchisleOpenSettings")
}
