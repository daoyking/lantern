// SapphireSettingsView.swift — Sapphire-shaped settings shell for Lantern.
//
// This file intentionally mirrors the measured Sapphire 3.7 settings window:
// 950×949, deep-blue gradient, 250pt left sidebar, 650pt content column,
// accent-blue selected row, and grouped feature pages. Paid-only pages are
// shown with a lock badge and do not expose controls.
//
// It does NOT use private APIs and does not fake backend-only features:
// unsupported pages render an honest local empty state.

import SwiftUI
import AppKit
import UniformTypeIdentifiers

// MARK: - Page model

enum SapphirePage: String, CaseIterable, Identifiable, Hashable {
    // General
    case overview
    case general
    case keyboardShortcuts
    case authentication
    case blip
    case nearbyShare
    case continuity

    // Notch
    case appearance
    case widgets
    case liveActivities
    case appActivities
    case fileProgress
    case lockScreen
    case notifications
    case hud

    // Widgets & content
    case music
    case weather
    case calendar
    case sports
    case finance
    case battery
    case audio
    case bluetooth
    case shortcuts
    case fileShelf
    case notes
    case clipboard
    case mirror
    case keepAwake

    // System & tools
    case systemEnhance
    case snapZones
    case fractalWindows
    case dock
    case mediaOptimizer
    case mouse
    case monitoring
    case devActivity
    case emoji
    case archives
    case apps
    case storage

    // Focus & security
    case eyeBreak
    case focusSession
    case appLock

    // Account & about
    case account
    case about

    var id: String { rawValue }

    var title: String {
        switch self {
        case .overview: return "概览"
        case .general: return "通用"
        case .keyboardShortcuts: return "键盘快捷键"
        case .authentication: return "认证"
        case .blip: return "Blip"
        case .nearbyShare: return "附近共享"
        case .continuity: return "连续互通"
        case .appearance: return "外观"
        case .widgets: return "小组件"
        case .liveActivities: return "实时活动"
        case .appActivities: return "App 活动"
        case .fileProgress: return "文件操作进度"
        case .lockScreen: return "锁屏"
        case .notifications: return "通知"
        case .hud: return "提示浮层"
        case .music: return "音乐"
        case .weather: return "天气"
        case .calendar: return "日历"
        case .sports: return "体育"
        case .finance: return "财经"
        case .battery: return "电池"
        case .audio: return "音频"
        case .bluetooth: return "蓝牙"
        case .shortcuts: return "快捷指令"
        case .fileShelf: return "文件暂存架"
        case .notes: return "便笺"
        case .clipboard: return "剪贴板"
        case .mirror: return "镜子"
        case .keepAwake: return "保持唤醒"
        case .systemEnhance: return "系统增强"
        case .snapZones: return "窗口分区"
        case .fractalWindows: return "Fractal Windows"
        case .dock: return "程序坞"
        case .mediaOptimizer: return "媒体优化"
        case .mouse: return "鼠标"
        case .monitoring: return "系统监控"
        case .devActivity: return "开发活动"
        case .emoji: return "表情"
        case .archives: return "归档与 DMG"
        case .apps: return "应用"
        case .storage: return "存储"
        case .eyeBreak: return "护眼休息"
        case .focusSession: return "专注时段"
        case .appLock: return "应用锁"
        case .account: return "账户"
        case .about: return "关于"
        }
    }

    var subtitle: String {
        switch self {
        case .overview: return "询问任何设置、获取建议，或让 Lantern 为你调整设置。"
        case .general: return "调整 Lantern 的全局行为、语言和菜单栏外观。"
        case .keyboardShortcuts: return "录制全局快捷键，把常用动作绑定到你顺手的组合键。"
        case .authentication: return "靠近与面容解锁。Lantern 只解锁自身面板，不替换 macOS 登录锁屏。"
        case .blip: return "本地可核验的 Gemini Live 助手对话，密钥仅存本机。"
        case .nearbyShare: return "在同一局域网的 Lantern 实例之间共享文本片段。"
        case .continuity: return "Bonjour 局域网设备发现 + 蓝牙扫描，均为本机公开框架。"
        case .appearance: return "调整刘海区域的显示、尺寸和动画。"
        case .widgets: return "选择刘海小组件、显示顺序和分隔线。"
        case .liveActivities: return "真实系统指标卡片：CPU / 内存 / 网络 / 电量 / 音量。"
        case .appActivities: return "NSWorkspace 前台 App 切换记录，仅名称与时间。"
        case .fileProgress: return "查看本地文件传输与下载进度。"
        case .lockScreen: return "锁屏界面上的小组件与信息。"
        case .notifications: return "通知与验证码相关设置。"
        case .hud: return "用真实音量键事件驱动自定义音量浮层。"
        case .music: return "管理正在播放内容与音乐相关动作。"
        case .weather: return "在刘海中显示本地天气。"
        case .calendar: return "在刘海中显示日历与下一个日程。"
        case .sports: return "ESPN 公开记分板，免密钥只读，覆盖主流联赛。"
        case .finance: return "新浪财经公开行情，免密钥只读，涨红跌绿。"
        case .battery: return "显示本机电量状态。"
        case .audio: return "系统 volume mixer 与逐应用音量控制。"
        case .bluetooth: return "蓝牙雷达信任设备与靠近解锁。"
        case .shortcuts: return "快速启动计时器与常用动作。"
        case .fileShelf: return "把文件暂存在刘海栏，随时取用。"
        case .notes: return "快速捕捉便笺并启动备忘录。"
        case .clipboard: return "剪贴板历史、纯文本粘贴与局域网共享。"
        case .mirror: return "AVFoundation 摄像头实时预览，画面不离开本机。"
        case .keepAwake: return "阻止 Mac 进入睡眠。"
        case .systemEnhance: return "系统级增强、进程管理与菜单栏整理。"
        case .snapZones: return "把窗口吸附到屏幕左右半侧。"
        case .fractalWindows: return "CGWindowList 真实窗口总览与激活。"
        case .dock: return "程序坞自动隐藏、尺寸与点击行为。"
        case .mediaOptimizer: return "完全本地运行：ImageIO 压缩图片、AVFoundation 转码音视频、Vision 提取文字；无需权限、不上传。"
        case .mouse: return "鼠标、滚动与指针行为。"
        case .monitoring: return "CPU、GPU、内存与网络遥测。"
        case .devActivity: return "开发相关工具与端口管理。"
        case .emoji: return "本地表情选择器，支持搜索、最近使用与肤色。"
        case .archives: return "归档解压与真实进度显示。"
        case .apps: return "保持已安装的应用为最新版本，并在清理前审阅关联数据。"
        case .storage: return "扫描你的用户目录，查看真实磁盘占用与最大的文件。完整扫描需授予完全磁盘访问。"
        case .eyeBreak: return "定时提醒休息，保护眼睛。"
        case .focusSession: return "专注时段与快速计时器。"
        case .appLock: return "选择受保护 App，切换/睡眠/闲置后要求触控 ID 或登录密码重新解锁。"
        case .account: return "本地账户资料、套餐状态与许可证密钥。不连接 Sapphire 官方账户服务。"
        case .about: return "版本、 bundle ID、许可证与更新检查。"
        }
    }

    /// Paid-only in Sapphire. Unlocked for the local developer/owner when a
    /// valid local Pro license is present (see `developerUnlocked` at call sites).
    /// Note: unlocking reveals the page honestly — B/C-class pages have no
    /// local implementation and show an explicit empty state, never fake data.
    func isPaidLocked(unlocked: Bool) -> Bool {
        guard !unlocked else { return false }
        switch self {
        case .blip, .continuity, .liveActivities, .appActivities,
             .sports, .finance, .mirror, .fractalWindows:
            return true
        default:
            return false
        }
    }

    var badge: String? { nil }

    var icon: String {
        switch self {
        case .overview: return "square.grid.2x2"
        case .general: return "gearshape"
        case .keyboardShortcuts: return "keyboard"
        case .authentication: return "faceid"
        case .blip: return "sparkles"
        case .nearbyShare: return "antenna.radiowaves.left.and.right"
        case .continuity: return "iphone.gen3.radiowaves.left.and.right"
        case .appearance: return "paintbrush"
        case .widgets: return "rectangle.grid.2x2"
        case .liveActivities: return "dot.radiowaves.left.and.right"
        case .appActivities: return "app.badge"
        case .fileProgress: return "arrow.down.circle"
        case .lockScreen: return "lock.rectangle"
        case .notifications: return "bell"
        case .hud: return "speaker.wave.2"
        case .music: return "music.note"
        case .weather: return "cloud.sun"
        case .calendar: return "calendar"
        case .sports: return "trophy"
        case .finance: return "chart.line.uptrend.xyaxis"
        case .battery: return "battery.100"
        case .audio: return "hifispeaker.2"
        case .bluetooth: return "bluetooth"
        case .shortcuts: return "bolt"
        case .fileShelf: return "folder"
        case .notes: return "note.text"
        case .clipboard: return "clipboard"
        case .mirror: return "camera"
        case .keepAwake: return "zzz"
        case .systemEnhance: return "wrench.and.screwdriver"
        case .snapZones: return "rectangle.leftthird"
        case .fractalWindows: return "square.on.square"
        case .dock: return "dock.rectangle"
        case .mediaOptimizer: return "waveform"
        case .mouse: return "mouse"
        case .monitoring: return "gauge"
        case .devActivity: return "chevron.left.forwardslash.chevron.right"
        case .emoji: return "face.smiling"
        case .archives: return "doc.zipper"
        case .apps: return "square.stack.3d.up"
        case .storage: return "internaldrive"
        case .eyeBreak: return "eye"
        case .focusSession: return "moon"
        case .appLock: return "lock"
        case .account: return "person.crop.circle"
        case .about: return "info.circle"
        }
    }

    var tileColor: Color {
        switch self {
        case .overview, .general, .widgets, .account, .about: return .blue
        case .keyboardShortcuts, .shortcuts, .systemEnhance, .devActivity: return .purple
        case .authentication, .lockScreen, .appLock, .eyeBreak, .focusSession: return .pink
        case .blip, .liveActivities, .appActivities, .notifications, .hud: return .indigo
        case .nearbyShare, .continuity, .bluetooth, .monitoring: return .teal
        case .appearance, .weather, .music, .calendar, .sports, .finance: return .orange
        case .fileProgress, .fileShelf, .archives, .storage, .apps: return .cyan
        case .battery, .audio, .keepAwake, .mediaOptimizer: return .green
        case .dock, .snapZones, .fractalWindows, .mouse: return .mint
        case .clipboard, .notes, .emoji: return .yellow
        case .mirror: return .gray
        }
    }

    var features: [AppFeature] {
        switch self {
        case .keyboardShortcuts: return [.keyboardShortcuts]
        case .authentication: return [.faceID, .bluetoothUnlock]
        case .nearbyShare: return [.nearbyShare, .syncClipboardAcrossDevices]
        case .appearance:
            return [.dynamicIslandEnabled, .menuBarHider]
        case .widgets:
            return [.dynamicIslandShowCPU, .dynamicIslandShowMemory, .dynamicIslandShowNetwork,
                    .dynamicIslandShowTime, .dynamicIslandShowDate, .dynamicIslandShowBattery,
                    .dynamicIslandShowVolume]
        case .fileProgress: return [.downloadMonitor]
        case .lockScreen: return [.lockScreenWidgets]
        case .notifications: return [.notificationSound]
        case .hud: return [.hud]
        case .music:
            return [.dynamicIslandShowMusic, .musicPlayPause, .musicNextTrack, .musicPrevTrack]
        case .weather: return [.dynamicIslandShowWeather]
        case .calendar: return [.dynamicIslandShowNextEvent, .launchCalendar]
        case .battery: return [.batteryDisplay, .dynamicIslandShowBattery]
        case .audio:
            return [.volumeMixer, .inputDeviceSelect, .audioToggle,
                    .soundVolumeUp, .soundVolumeDown, .soundMuteToggle, .systemSounds]
        case .bluetooth: return [.bluetoothRadar, .bluetoothUnlock]
        case .shortcuts: return [.timerStart5, .timerStart10, .timerStart25]
        case .fileShelf: return [.fileShelf, .fileShredder]
        case .notes: return [.notesCapture, .launchNotes]
        case .clipboard:
            return [.clipboardHistory, .pasteAsPlainText, .syncClipboardAcrossDevices, .nearbyShare]
        case .keepAwake: return [.keepAwake]
        case .systemEnhance: return [.forceQuitDialog, .processKiller, .menuBarHider]
        case .snapZones: return [.windowSnap]
        case .dock: return [.autoHideDock, .minimizeOnClickDock, .dockSize]
        case .mouse:
            return [.invertScroll, .mouseSensitivity, .doubleClickSpeed, .cursorSize, .keyboardRepeatRate]
        case .monitoring:
            return [.cpuMonitor, .gpuMonitor, .memoryMonitor, .networkMonitor]
        case .devActivity: return [.portControl, .colorPicker]
        case .emoji: return [.emoji]
        case .archives: return [.archives]
        case .eyeBreak: return [.eyeBreak]
        case .focusSession: return [.focusMode, .quickTimer]
        default: return []
        }
    }
}

struct SapphireSidebarGroup: Identifiable {
    let id = UUID()
    let title: String?
    let items: [SapphirePage]

    static let all: [SapphireSidebarGroup] = [
        .init(title: nil, items: [.overview, .general, .keyboardShortcuts, .authentication,
                                  .blip, .nearbyShare, .continuity, .account]),
        .init(title: "刘海区域", items: [.appearance, .widgets, .liveActivities, .appActivities,
                                    .fileProgress, .lockScreen, .notifications, .hud]),
        .init(title: "小组件与内容", items: [.music, .weather, .calendar, .sports, .finance,
                                       .battery, .audio, .bluetooth, .shortcuts, .fileShelf,
                                       .notes, .clipboard, .mirror, .keepAwake]),
        .init(title: "系统与工具", items: [.systemEnhance, .snapZones, .fractalWindows, .dock,
                                     .mediaOptimizer, .mouse, .monitoring, .devActivity,
                                     .emoji, .archives, .apps, .storage]),
        .init(title: "专注与安全", items: [.eyeBreak, .focusSession, .appLock]),
        .init(title: nil, items: [.about])
    ]
}

// MARK: - Root shell

struct SapphireSettingsView: View {
    @State private var selectedPage: SapphirePage = .overview
    @State private var searchText = ""

    var body: some View {
        HStack(spacing: 0) {
            sidebar
            content
        }
        .frame(width: 950, height: 949)
        .background(
            LinearGradient(
                colors: [
                    Color(red: 0.04, green: 0.12, blue: 0.27),
                    Color(red: 0.05, green: 0.20, blue: 0.50),
                    Color(red: 0.07, green: 0.28, blue: 0.68)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
        .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .stroke(Color.white.opacity(0.12), lineWidth: 0.5)
        )
        .preferredColorScheme(.dark)
        .accentColor(.blue)
        .onExitCommand { NSApp.keyWindow?.close() }
    }

    // MARK: Sidebar

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Sapphire uses fullSizeContentView, so the top 38pt is the
            // traffic-light strip. Keep all sidebar content below it.
            Color.clear.frame(height: 38)

            HStack(spacing: 7) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.white.opacity(0.45))
                TextField("搜索设置", text: $searchText)
                    .textFieldStyle(.plain)
                    .font(.system(size: 13))
                    .foregroundStyle(.white)
            }
            .padding(.horizontal, 10)
            .frame(height: 30)
            .background(Color.white.opacity(0.08))
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .padding(.horizontal, 12)

            accountCard
                .padding(.top, 8)
                .padding(.horizontal, 12)

            ScrollView(showsIndicators: false) {
                LazyVStack(alignment: .leading, spacing: 2) {
                    ForEach(SapphireSidebarGroup.all) { group in
                        let items = group.items.filter { page in
                            searchText.isEmpty || page.title.localizedCaseInsensitiveContains(searchText)
                        }
                        if !items.isEmpty {
                            if let title = group.title {
                                Text(title)
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(.white.opacity(0.42))
                                    .padding(.horizontal, 18)
                                    .padding(.top, 12)
                                    .padding(.bottom, 4)
                            }
                            ForEach(items) { page in
                                SidebarRow(
                                    page: page,
                                    isSelected: selectedPage == page,
                                    unlocked: developerUnlocked
                                ) {
                                    if !page.isPaidLocked(unlocked: developerUnlocked) { selectedPage = page }
                                }
                            }
                        }
                    }
                }
                .padding(.top, 8)
            }
            .frame(maxHeight: .infinity)

            Divider().background(Color.white.opacity(0.08))

            SidebarRow(page: .about, isSelected: selectedPage == .about) {
                selectedPage = .about
            }
            .padding(.horizontal, 12)
            .padding(.top, 4)

            Button {
                NSApp.terminate(nil)
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "power")
                        .font(.system(size: 14, weight: .semibold))
                        .frame(width: 24)
                    Text("退出")
                        .font(.system(size: 13, weight: .medium))
                    Spacer()
                }
                .foregroundStyle(Color(red: 1.0, green: 0.35, blue: 0.38))
                .padding(.horizontal, 18)
                .frame(height: 36)
                .background(Color.clear)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 12)
            .padding(.bottom, 10)
        }
        .frame(width: 250)
        .background(
            LinearGradient(
                colors: [
                    Color(red: 0.025, green: 0.06, blue: 0.15),
                    Color(red: 0.03, green: 0.09, blue: 0.22)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        )
    }

    private var accountCard: some View {
        Button { selectedPage = .account } label: {
            HStack(spacing: 10) {
                ZStack {
                    Circle().fill(account.isPro ? Color.blue.opacity(0.65) : Color.white.opacity(0.10))
                    Text(account.initials)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.white)
                }
                .frame(width: 36, height: 36)

                VStack(alignment: .leading, spacing: 1) {
                    Text(account.isSignedIn ? account.displayName : "未登录")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.white)
                    Text(account.plan.displayName)
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.55))
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.35))
            }
            .padding(.horizontal, 9)
            .frame(height: 58)
            .background(Color.white.opacity(0.055))
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: Content

    private var content: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(selectedPage.title)
                        .font(.system(size: 28, weight: .semibold))
                        .foregroundStyle(.white)
                    Text(selectedPage.subtitle)
                        .font(.system(size: 12))
                        .foregroundStyle(.white.opacity(0.55))
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 12)
                if selectedPage == .apps {
                    HStack(spacing: 5) {
                        Circle().fill(Color.blue).frame(width: 6, height: 6)
                        Text("本地版")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.blue)
                    }
                    .padding(.top, 7)
                }
            }
            .padding(.horizontal, 28)
            .padding(.top, 34)
            .padding(.bottom, 18)

            ScrollView(showsIndicators: true) {
                pageContent(selectedPage)
                    .padding(.horizontal, 28)
                    .padding(.bottom, 28)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder
    private func pageContent(_ page: SapphirePage) -> some View {
        if page.isPaidLocked(unlocked: developerUnlocked) {
            SapphireLockedPage(page: page)
        } else {
            switch page {
            case .overview:
                overviewPage
            case .general:
                generalPage
            case .appearance:
                appearancePage
            case .authentication:
                authenticationPage
            case .clipboard:
                clipboardPage
            case .audio:
                audioPage
            case .apps:
                appsPage
            case .storage:
                storagePage
            case .appLock:
                appLockPage
            case .mediaOptimizer:
                mediaOptimizerPage
            case .mirror:
                mirrorPage
            case .fractalWindows:
                fractalWindowsPage
            case .appActivities:
                appActivitiesPage
            case .liveActivities:
                liveActivitiesPage
            case .finance:
                financePage
            case .sports:
                sportsPage
            case .blip:
                blipPage
            case .continuity:
                continuityPage
            case .account:
                accountPage
            case .about:
                aboutPage
            default:
                standardPage(page)
            }
        }
    }

    // MARK: Pages

    private var overviewPage: some View {
        VStack(alignment: .leading, spacing: 18) {
            SapphireCard(title: "状态", subtitle: "Lantern 当前会话的真实运行状态", icon: "bolt.fill") {
                HStack(spacing: 12) {
                    StatusTile(title: "刘海", value: runtime.activeFeatures.contains(.dynamicIslandEnabled) ? "已开启" : "已关闭", color: .blue)
                    StatusTile(title: "音量 HUD", value: runtime.activeFeatures.contains(.hud) ? "已开启" : "已关闭", color: .purple)
                    StatusTile(title: "剪贴板", value: runtime.activeFeatures.contains(.clipboardHistory) ? "记录中" : "已关闭", color: .orange)
                }
            }

            SapphireCard(title: "快速入口", subtitle: "常用功能与本次新增能力", icon: "square.grid.2x2") {
                QuickLinkRow(title: "归档与 DMG", detail: "本地解压 + 真实进度") { selectedPage = .archives }
                QuickLinkRow(title: "表情", detail: "本地选择器 + 真实键入") { selectedPage = .emoji }
                QuickLinkRow(title: "键盘快捷键", detail: "录制全局热键") { selectedPage = .keyboardShortcuts }
                QuickLinkRow(title: "提示浮层", detail: "音量键驱动的自定义 HUD") { selectedPage = .hud }
            }
        }
    }

    private var generalPage: some View {
        VStack(alignment: .leading, spacing: 18) {
            SapphireCard(title: "行为", subtitle: "全局语言与面板表现", icon: "gearshape") {
                Picker("App 语言", selection: $language) {
                    ForEach(AppLanguage.allCases) { lang in
                        Text(lang.displayName).tag(lang)
                    }
                }
                .onChange(of: language) { _, newValue in AppLanguage.current = newValue }

                SapphireToggleRow(title: "显示动画", detail: "面板切换与卡片过渡动画", isOn: $showAnimations)

                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("面板不透明度")
                            .font(.system(size: 14))
                        Spacer()
                        Text("\(Int(opacity * 100))%")
                            .font(.system(size: 12))
                            .foregroundStyle(.white.opacity(0.55))
                    }
                    Slider(value: $opacity, in: 0.5...1.0, step: 0.05)
                }
                .padding(.vertical, 6)
            }

            SapphireCard(title: "菜单栏", subtitle: "按钮 + 默认长度 · 折叠内容由你决定", icon: "menubar.rectangle") {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("收起按钮")
                            .font(.system(size: 13, weight: .medium))
                        Spacer()
                        Label("始终显示", systemImage: "checkmark.circle.fill")
                            .font(.system(size: 11))
                            .foregroundStyle(.green)
                    }
                    Text("菜单栏右侧的 « 按钮始终可见：点击收起，变成 » 后点击展开。")
                        .font(.system(size: 10))
                        .foregroundStyle(.white.opacity(0.45))
                        .fixedSize(horizontal: false, vertical: true)

                    Divider().background(Color.white.opacity(0.12))

                    HStack {
                        Text("分隔条默认长度")
                            .font(.system(size: 14))
                        Spacer()
                        Text("\(Int(dividerWidth)) pt")
                            .font(.system(size: 12))
                            .foregroundStyle(.white.opacity(0.55))
                        Button("恢复默认") {
                            let fallback = Double(MenuBarHiderService.defaultDividerWidth)
                            dividerWidth = fallback
                            menuBarHider.dividerWidth = CGFloat(fallback)
                        }
                        .buttonStyle(.plain)
                        .font(.system(size: 11))
                        .foregroundStyle(.blue)
                    }
                    Slider(value: $dividerWidth, in: 6...80, step: 1)
                        .onChange(of: dividerWidth) { _, newValue in
                            menuBarHider.dividerWidth = CGFloat(newValue)
                        }
                    Text("长度只决定箭头左侧的预留空间；不会自动隐藏任何图标。")
                        .font(.system(size: 10))
                        .foregroundStyle(.white.opacity(0.45))
                        .fixedSize(horizontal: false, vertical: true)

                    Divider().background(Color.white.opacity(0.12))

                    HStack {
                        Text("收起范围")
                            .font(.system(size: 13, weight: .medium))
                        Spacer()
                        Text("分隔条左侧")
                            .font(.system(size: 11))
                            .foregroundStyle(.white.opacity(0.5))
                    }
                    Text("当前使用分隔条模式：按住 Command 拖动图标，把需要保持可见的图标放到分隔条右侧；点击 « 只收起左侧图标。按钮始终可见，随时可以展开。")
                        .font(.system(size: 10))
                        .foregroundStyle(.white.opacity(0.45))
                        .fixedSize(horizontal: false, vertical: true)

                    Text("macOS 27 的原生隐藏接口会连 Lantern 自己的箭头一起隐藏，因此当前构建不使用它。分隔条模式可预测、可恢复。")
                        .font(.system(size: 10))
                        .foregroundStyle(.white.opacity(0.35))
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.vertical, 6)
            }
        }
    }

    /// Sapphire Appearance page — every control maps to a real, persisted
    /// notch-engine parameter and applies live. No decorative switches.
    private var appearancePage: some View {
        VStack(alignment: .leading, spacing: 18) {
            SapphireCard(title: "刘海显示", subtitle: "控制刘海层是否启用与外观总开关", icon: "rectangle.topthird.inset.filled") {
                SapphireToggleRow(
                    title: "启用灵动岛",
                    detail: "在屏幕顶部绘制真实刘海/灵动岛窗口",
                    isOn: Binding(
                        get: { runtime.activeFeatures.contains(.dynamicIslandEnabled) },
                        set: { _ in runtime.toggle(.dynamicIslandEnabled) }
                    )
                )
                Text("关闭后刘海窗口完全移除；下面的参数会保留，下次开启立即生效。")
                    .font(.system(size: 10))
                    .foregroundStyle(.white.opacity(0.45))
                    .fixedSize(horizontal: false, vertical: true)
            }

            SapphireCard(title: "尺寸", subtitle: "真实驱动刘海窗口的展开几何", icon: "arrow.left.and.right") {
                AppearanceSliderRow(
                    title: "展开宽度", value: $notch.expandedWidth,
                    range: NotchAppearance.Ranges.expandedWidth, step: 10, unit: "pt",
                    onChanged: applyNotchAppearance
                )
                AppearancePickerRow(
                    title: "自定义刘海尺寸",
                    detail: "覆盖系统测得的刘海宽高（外接屏/刘海贴合不准时开启）",
                    isOn: $notch.useCustomSize,
                    onChanged: applyNotchAppearance
                )
                if notch.useCustomSize {
                    AppearanceSliderRow(
                        title: "刘海宽度", value: $notch.customClosedWidth,
                        range: NotchAppearance.Ranges.customClosedWidth, step: 1, unit: "pt",
                        onChanged: applyNotchAppearance
                    )
                    AppearanceSliderRow(
                        title: "刘海高度", value: $notch.customBandHeight,
                        range: NotchAppearance.Ranges.customBandHeight, step: 1, unit: "pt",
                        onChanged: applyNotchAppearance
                    )
                }
                Button("恢复默认尺寸") { notch.resetAll(); applyNotchAppearance() }
                    .buttonStyle(.plain)
                    .font(.system(size: 11))
                    .foregroundStyle(.blue)
                    .padding(.top, 2)
            }

            SapphireCard(title: "圆角", subtitle: "闭合药丸与展开卡片的真实圆角半径", icon: "corner.upright") {
                AppearanceSliderRow(
                    title: "闭合圆角", value: $notch.closedCornerRadius,
                    range: NotchAppearance.Ranges.closedCornerRadius, step: 1, unit: "pt",
                    onChanged: applyNotchAppearance
                )
                AppearanceSliderRow(
                    title: "展开圆角", value: $notch.expandedCornerRadius,
                    range: NotchAppearance.Ranges.expandedCornerRadius, step: 1, unit: "pt",
                    onChanged: applyNotchAppearance
                )
            }

            SapphireCard(title: "动画", subtitle: "四套真实弹簧预设 + 悬停缩放", icon: "waveform.path.ecg") {
                VStack(alignment: .leading, spacing: 6) {
                    Text("展开/收起手感")
                        .font(.system(size: 14))
                    Picker("动画预设", selection: $notch.springProfile) {
                        ForEach([NotchSpringProfile.snappy, .fluid, .bouncy, .calm], id: \.self) { p in
                            Text(p.displayName).tag(p)
                        }
                    }
                    .pickerStyle(.segmented)
                    .onChange(of: notch.springProfile) { _, _ in applyNotchAppearance() }
                    Text(notch.springProfile.feelDescription)
                        .font(.system(size: 10))
                        .foregroundStyle(.white.opacity(0.45))
                }
                .padding(.vertical, 4)

                Divider().background(Color.white.opacity(0.12))

                AppearanceSliderRow(
                    title: "悬停缩放", value: $notch.hoverScale,
                    range: NotchAppearance.Ranges.hoverScale, step: 0.01, unit: "×",
                    onChanged: applyNotchAppearance
                )
                Text("指针靠近刘海时的放大倍数，Sapphire 默认 1.10×。")
                    .font(.system(size: 10))
                    .foregroundStyle(.white.opacity(0.45))
            }

            Text("所有更改即时写入本机并作用于刘海引擎；重启 Lantern 后保留。")
                .font(.system(size: 10))
                .foregroundStyle(.white.opacity(0.35))
        }
    }

    private func applyNotchAppearance() {
        DynamicIslandService.shared?.applyAppearance()
    }

    private var authenticationPage: some View {
        VStack(alignment: .leading, spacing: 18) {
            SapphireCard(title: "靠近与面容解锁", subtitle: "仅解锁 Lantern 面板", icon: "faceid") {
                if runtime.activeFeatures.contains(.faceID) {
                    FaceIDSection(service: FaceIDService.shared)
                }
                if runtime.activeFeatures.contains(.bluetoothUnlock) {
                    BluetoothUnlockSection(service: BluetoothUnlockService.shared)
                }
                SapphireFeatureList(features: [.faceID, .bluetoothUnlock])
            }
            Text("边界：Sapphire 的登录锁屏解锁依赖私有 API 与系统 helper。Lantern 坚持公开 API，因此只解锁自身面板。")
                .font(.system(size: 11))
                .foregroundStyle(.white.opacity(0.45))
                .padding(.horizontal, 4)
        }
    }

    private var clipboardPage: some View {
        VStack(alignment: .leading, spacing: 18) {
            if let clipboard = ClipboardService.shared {
                SapphireCard(title: "剪贴板历史", subtitle: "复制内容后即时出现在这里", icon: "clipboard") {
                    ClipboardHistorySection(service: clipboard)
                }
            }
            if runtime.activeFeatures.contains(.nearbyShare) {
                SapphireCard(title: "附近共享", subtitle: "同一局域网的 Lantern 实例", icon: "antenna.radiowaves.left.and.right") {
                    NearbySection()
                }
            }
            SapphireCard(title: "行为", subtitle: "剪贴板与共享开关", icon: "doc.on.clipboard") {
                SapphireFeatureList(features: SapphirePage.clipboard.features)
            }
        }
    }

    private var audioPage: some View {
        VStack(alignment: .leading, spacing: 18) {
            if let perApp = PerAppAudioService.shared {
                SapphireCard(title: "逐应用音量", subtitle: "选择前台 App 后单独调整音量", icon: "hifispeaker.2") {
                    PerAppAudioSection(service: perApp)
                }
            }
            if runtime.activeFeatures.contains(.systemSounds) {
                SapphireCard(title: "系统音效", subtitle: "自定义系统提示音", icon: "speaker.wave.3") {
                    SystemSoundsSection(service: SystemSoundsService.shared)
                }
            }
            SapphireCard(title: "音频控制", subtitle: "音量、输入设备与媒体键", icon: "speaker.wave.2") {
                SapphireFeatureList(features: SapphirePage.audio.features)
            }
        }
    }

    private var appsPage: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 10) {
                Button("更新") {}
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                Button("卸载") {}
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                Spacer()
            }

            HStack(spacing: 12) {
                SummaryTile(title: "可用更新", value: "—", detail: "本地版不接入账户更新服务", color: .blue)
                SummaryTile(title: "已是最新", value: "—", detail: "需要 Sapphire 账户", color: .green)
                SummaryTile(title: "需要关注", value: "—", detail: "需要 Sapphire 账户", color: .orange)
            }

            SapphireCard(title: "已安装应用的更新", subtitle: "本地版不读取 Sapphire 更新源", icon: "square.stack.3d.up") {
                VStack(alignment: .leading, spacing: 8) {
                    Text("此处保留与 Sapphire 一致的页面结构。Lantern 不伪装有可用更新，也不上传本机应用清单。")
                        .font(.system(size: 12))
                        .foregroundStyle(.white.opacity(0.55))
                    HStack(spacing: 8) {
                        ForEach(["更新", "已是最新", "需要关注", "已忽略", "全部"], id: \.self) { filter in
                            Text(filter)
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(filter == "更新" ? .white : .white.opacity(0.6))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 5)
                                .background(filter == "更新" ? Color.blue : Color.white.opacity(0.06))
                                .clipShape(Capsule())
                        }
                        Spacer()
                    }
                }
            }
        }
    }

    private var storagePage: some View {
        VStack(alignment: .leading, spacing: 18) {
            // FDA status banner — honest about the degraded path.
            HStack(spacing: 10) {
                Image(systemName: permissions.fullDiskAccess.isGranted ? "checkmark.shield.fill" : "shield.slash")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(permissions.fullDiskAccess.isGranted ? .green : .orange)
                VStack(alignment: .leading, spacing: 2) {
                    Text(permissions.fullDiskAccess.isGranted ? "完全磁盘访问：已授予" : "完全磁盘访问：未授予")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.white)
                    Text(permissions.fullDiskAccess.isGranted
                         ? "可扫描全部用户目录，包括应用容器与邮件。"
                         : "仍可扫描下载/文稿/桌面等，受保护目录会被跳过。")
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.55))
                }
                Spacer()
                if !permissions.fullDiskAccess.isGranted {
                    Button("授予") {
                        Permissions.shared.openSystemPreferences(for: .fullDiskAccess)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
            }
            .padding(12)
            .background((permissions.fullDiskAccess.isGranted ? Color.green : Color.orange).opacity(0.10))
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

            StorageSection(service: StorageService.shared)
        }
    }

    private var appLockPage: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 10) {
                Image(systemName: "hand.raised.fingers.spread.fill")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.blue)
                VStack(alignment: .leading, spacing: 2) {
                    Text("使用系统触控 ID / 登录密码")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.white)
                    Text("Lantern 不保存任何密码，验证全部由系统安全隔区完成。")
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.55))
                }
                Spacer()
            }
            .padding(12)
            .background(Color.blue.opacity(0.10))
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

            SapphireCard(title: "应用锁", subtitle: "受保护 App 与重新锁定策略", icon: "lock.app.dashed") {
                AppLockSection(service: AppLockService.shared)
            }
        }
    }

    private var mediaOptimizerPage: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 10) {
                Image(systemName: "checkmark.shield.fill")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.green)
                VStack(alignment: .leading, spacing: 2) {
                    Text("完全本地 · 无需权限 · 不上传")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.white)
                    Text("ImageIO / AVFoundation / Vision 均为系统框架，与 Sapphire 的实现方式一致。")
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.55))
                }
                Spacer()
            }
            .padding(12)
            .background(Color.green.opacity(0.10))
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

            MediaOptimizerSection(service: MediaOptimizerService.shared)
        }
    }

    // MARK: - Pages formerly locked (now real, functional implementations)

    private func capabilityBanner(icon: String, color: Color, title: String, detail: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon).font(.system(size: 15, weight: .semibold)).foregroundStyle(color)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 13, weight: .semibold)).foregroundStyle(.white)
                Text(detail).font(.system(size: 11)).foregroundStyle(.white.opacity(0.55))
            }
            Spacer()
        }
        .padding(12)
        .background(color.opacity(0.10))
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private var mirrorPage: some View {
        VStack(alignment: .leading, spacing: 18) {
            capabilityBanner(icon: "hand.raised.app.fill", color: .green,
                             title: "公开 API · 画面不离开本机",
                             detail: "AVCaptureSession 为系统公开框架；预览只在窗口内显示，拍照保存到「下载」。")
            MirrorSection()
        }
    }

    private var fractalWindowsPage: some View {
        VStack(alignment: .leading, spacing: 18) {
            capabilityBanner(icon: "square.on.square", color: .cyan,
                             title: "真实窗口枚举 · 无平铺动画引擎",
                             detail: "CGWindowList 枚举屏幕窗口；Sapphire 的窗口平铺/动画依赖私有 API，Lantern 以公开 API 提供等价的总览与激活。")
            WindowOverviewSection()
        }
    }

    private var appActivitiesPage: some View {
        VStack(alignment: .leading, spacing: 18) {
            capabilityBanner(icon: "app.badge", color: .indigo,
                             title: "仅记录前台 App 名称与时间",
                             detail: "NSWorkspace 通知驱动，不记录按键、不截屏、不上传。")
            AppActivitySection()
        }
    }

    private var liveActivitiesPage: some View {
        VStack(alignment: .leading, spacing: 18) {
            capabilityBanner(icon: "dot.radiowaves.left.and.right", color: .purple,
                             title: "真实系统指标卡片",
                             detail: "复用 SystemMetrics 采集 CPU / 内存 / 网络 / 电量 / 音量，全部本机读取。")
            LiveActivitySection()
        }
    }

    private var financePage: some View {
        VStack(alignment: .leading, spacing: 18) {
            capabilityBanner(icon: "chart.line.uptrend.xyaxis", color: .green,
                             title: "公开数据源 · 涨红跌绿",
                             detail: "新浪财经免密钥接口，仅发起只读请求；离线或接口变更时明确提示，不展示假数据。")
            FinanceSection()
        }
    }

    private var sportsPage: some View {
        VStack(alignment: .leading, spacing: 18) {
            capabilityBanner(icon: "trophy", color: .orange,
                             title: "ESPN 公开记分板",
                             detail: "免密钥只读接口，覆盖 NBA / MLB / NFL / NHL / 英超；无赛事时如实说明。")
            SportsSection()
        }
    }

    private var blipPage: some View {
        VStack(alignment: .leading, spacing: 18) {
            capabilityBanner(icon: "sparkles", color: .blue,
                             title: "本地可核验的助手对话",
                             detail: "复用 Gemini Live 双向会话；密钥仅存本机。Sapphire 的屏幕感知/自主操作依赖其付费云端，不在此复刻。")
            BlipSection()
        }
    }

    private var continuityPage: some View {
        VStack(alignment: .leading, spacing: 18) {
            capabilityBanner(icon: "iphone.gen3.radiowaves.left.and.right", color: .cyan,
                             title: "真实设备发现 · 不伪造配对",
                             detail: "Bonjour 局域网发现 + 蓝牙扫描。完整互传/摄像头共享依赖 Sapphire 的手机配套 App 与私有显示 API。")
            ContinuitySection()
        }
    }

    private var aboutPage: some View {
        VStack(alignment: .leading, spacing: 18) {
            SapphireCard(title: "关于 Lantern", subtitle: "版本与许可证", icon: "info.circle") {
                LabeledContent("版本", value: MenuPanelView.appVersion)
                LabeledContent("Bundle ID", value: "me.lantern.menubar")
                LabeledContent("许可证", value: "GPL-3.0")
            }
            SapphireCard(title: "更新", subtitle: "只检查 Lantern 自身的 GitHub Release", icon: "arrow.down.circle") {
                HStack {
                    Button("检查更新") { update.checkForUpdate() }
                        .buttonStyle(.bordered)
                    Spacer()
                    if update.hasUpdate, let latest = update.latestVersion {
                        Button("\(latest) 可下载") { update.openReleasePage() }
                            .buttonStyle(.borderedProminent)
                    } else if let error = update.lastError {
                        Text(error).font(.caption).foregroundStyle(.white.opacity(0.45))
                    } else if update.latestVersion != nil {
                        Text("已是最新").font(.caption).foregroundStyle(.white.opacity(0.45))
                    }
                }
            }
        }
    }

    private var accountPage: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 14) {
                    ZStack {
                        Circle().fill(account.isPro ? Color.blue.opacity(0.7) : Color.white.opacity(0.12))
                        Text(account.initials)
                            .font(.system(size: 22, weight: .semibold))
                            .foregroundStyle(.white)
                    }
                    .frame(width: 56, height: 56)

                    VStack(alignment: .leading, spacing: 3) {
                        Text(account.isSignedIn ? account.displayName : "未登录")
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(.white)
                        Text(account.isSignedIn ? account.email : "点击“账户”页签登录本地账户")
                            .font(.system(size: 12))
                            .foregroundStyle(.white.opacity(0.55))
                    }
                    Spacer()
                    Text(account.plan.displayName)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(account.isPro ? .blue : .white.opacity(0.6))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(account.isPro ? Color.blue.opacity(0.18) : Color.white.opacity(0.07))
                        .clipShape(Capsule())
                }

                Divider().background(Color.white.opacity(0.10))

                HStack(spacing: 8) {
                    Button {
                        isRefreshing = true
                        account.refresh()
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                            isRefreshing = false
                        }
                    } label: {
                        Label(isRefreshing ? "已刷新" : "刷新", systemImage: "arrow.clockwise")
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)

                    Button {
                        account.signOut()
                    } label: {
                        Label("退出登录", systemImage: "rectangle.portrait.and.arrow.right")
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .disabled(!account.isSignedIn)
                    Spacer()
                }

                if let message = account.lastMessage {
                    Text(message)
                        .font(.system(size: 11))
                        .foregroundStyle(.blue.opacity(0.9))
                }
            }
            .padding(16)
            .background(Color.white.opacity(0.065))
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(Color.white.opacity(0.10), lineWidth: 0.5)
            )

            Picker("", selection: $accountTab) {
                ForEach(AccountTab.allCases, id: \.self) { tab in
                    Text(tab.rawValue).tag(tab)
                }
            }
            .pickerStyle(.segmented)

            switch accountTab {
            case .overview:
                accountOverviewTab
            case .billing:
                accountBillingTab
            case .feedback:
                accountFeedbackTab
            case .account:
                accountDetailsTab
            }
        }
    }

    private var accountOverviewTab: some View {
        VStack(alignment: .leading, spacing: 18) {
            SapphireCard(title: "本地账户", subtitle: "所有信息只保存在这台 Mac", icon: "house") {
                HStack(spacing: 12) {
                    StatusTile(title: "登录状态", value: account.isSignedIn ? "已登录" : "未登录", color: account.isSignedIn ? .green : .orange)
                    StatusTile(title: "套餐", value: account.isPro ? "Pro" : "Free", color: account.isPro ? .blue : .gray)
                    StatusTile(title: "许可证", value: account.licenseKey == nil ? "无" : "有效", color: account.licenseKey == nil ? .orange : .green)
                }
            }
            SapphireCard(title: "隐私边界", subtitle: "刻意不实现的部分", icon: "hand.raised") {
                VStack(alignment: .leading, spacing: 8) {
                    Text("• 不连接 Sapphire 官方账户、许可证或支付服务。")
                    Text("• 不上传昵称、邮箱、许可证或本机应用清单。")
                    Text("• SPH- 开头的官方许可证不会被校验或伪装解锁。")
                    Text("• 本机开发者默认全解锁：所有功能页可进入，与账户/许可证无关；无本地实现者如实标注，不伪造数据。")
                }
                .font(.system(size: 12))
                .foregroundStyle(.white.opacity(0.6))
            }
        }
    }

    private var accountBillingTab: some View {
        VStack(alignment: .leading, spacing: 18) {
            SapphireCard(title: "套餐", subtitle: "本地演示套餐，没有真实支付", icon: "creditcard") {
                HStack(spacing: 12) {
                    SummaryTile(title: "当前套餐", value: account.plan.displayName, detail: "仅本机有效", color: .blue)
                    SummaryTile(title: "许可来源", value: account.licenseKey == nil ? "未激活" : "本地生成", detail: "LAN- 前缀密钥", color: .purple)
                }
                Divider().background(Color.white.opacity(0.10))
                Text("Sapphire 的账单、订阅与发票由官方服务处理。Lantern 不接入这些后端，也不生成可支付的订单。")
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.55))
            }
        }
    }

    private var accountFeedbackTab: some View {
        SapphireCard(title: "优先反馈", subtitle: "需要 Sapphire 账户服务", icon: "envelope.badge") {
            VStack(alignment: .leading, spacing: 8) {
                Text("Sapphire 的优先反馈通道依赖其账户与工单后端。Lantern 保持本地优先，不会把你的反馈发送到任何服务器。")
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.55))
            }
        }
    }

    private var accountDetailsTab: some View {
        VStack(alignment: .leading, spacing: 18) {
            SapphireCard(title: "个人资料", subtitle: "昵称与邮箱保存在本机 UserDefaults", icon: "person.text.rectangle") {
                VStack(alignment: .leading, spacing: 8) {
                    TextField("昵称", text: $signInName)
                        .textFieldStyle(.roundedBorder)
                    TextField("邮箱", text: $signInEmail)
                        .textFieldStyle(.roundedBorder)
                    HStack {
                        Button("登录 / 更新资料") {
                            account.signIn(name: signInName, email: signInEmail)
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                        Spacer()
                    }
                }
            }
            SapphireCard(title: "许可证密钥", subtitle: "仅识别 LAN- 本地演示密钥", icon: "key.fill") {
                VStack(alignment: .leading, spacing: 8) {
                    if let key = account.maskedLicenseKey {
                        HStack {
                            Text(key)
                                .font(.system(size: 12, design: .monospaced))
                                .foregroundStyle(.white.opacity(0.8))
                            Spacer()
                            Button {
                                NSPasteboard.general.clearContents()
                                NSPasteboard.general.setString(account.licenseKey ?? "", forType: .string)
                            } label: {
                                Label("复制", systemImage: "doc.on.doc")
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                            Button {
                                account.removeLicense()
                            } label: {
                                Label("移除", systemImage: "trash")
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                        }
                    } else {
                        Text("尚未应用许可证。")
                            .font(.system(size: 12))
                            .foregroundStyle(.white.opacity(0.55))
                    }
                    Divider().background(Color.white.opacity(0.10))
                    TextField("LAN-XXXX-XXXX-XXXX-XXXX", text: $licenseInput)
                        .textFieldStyle(.roundedBorder)
                    HStack(spacing: 8) {
                        Button("应用许可证") {
                            account.applyLicense(licenseInput)
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                        Button("生成试用密钥") {
                            licenseInput = account.generateLocalTrialLicense()
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        Spacer()
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func standardPage(_ page: SapphirePage) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            if page.features.isEmpty {
                SapphireCard(title: page.title, subtitle: "当前版本没有可本地实现的内容", icon: page.icon) {
                    Text("Lantern 不伪造需要后端、私有 API 或付费服务的数据。此页保留 Sapphire 的信息架构与视觉形态。")
                        .font(.system(size: 12))
                        .foregroundStyle(.white.opacity(0.55))
                }
            } else {
                SapphireCard(title: "设置", subtitle: page.subtitle, icon: page.icon) {
                    SapphireFeatureList(features: page.features)
                }
            }

            advancedSections(for: page)
        }
    }

    @ViewBuilder
    private func advancedSections(for page: SapphirePage) -> some View {
        switch page {
        case .keyboardShortcuts:
            if runtime.activeFeatures.contains(.keyboardShortcuts) {
                SapphireCard(title: "快捷键", subtitle: "点击录制，Esc 取消，Delete 清除", icon: "keyboard") {
                    ShortcutsSection(service: HotkeyService.shared)
                }
            }
        case .hud:
            if runtime.activeFeatures.contains(.hud) {
                SapphireCard(title: "预览", subtitle: "实时读取系统音量", icon: "speaker.wave.2") {
                    HUDSection(service: HUDService.shared)
                }
            }
        case .archives:
            if runtime.activeFeatures.contains(.archives) {
                SapphireCard(title: "归档操作", subtitle: "ditto / unzip / tar 真实进度", icon: "doc.zipper") {
                    ArchivesSection(service: ArchiveService.shared)
                }
            }
        case .emoji:
            if runtime.activeFeatures.contains(.emoji) {
                SapphireCard(title: "表情选择器", subtitle: "辅助功能权限可启用真实键入", icon: "face.smiling") {
                    EmojiSection(service: EmojiService.shared)
                }
            }
        case .music:
            SapphireCard(title: "正在播放", subtitle: "Apple Music / Spotify", icon: "music.note") {
                SapphireFeatureList(features: [.dynamicIslandShowMusic, .musicPlayPause, .musicNextTrack, .musicPrevTrack])
            }
        case .monitoring:
            SapphireCard(title: "实时监控", subtitle: "与刘海同源的真实系统读数", icon: "chart.xyaxis.line") {
                LiveMetricsCard()
            }
        case .battery:
            SapphireCard(title: "电池状态", subtitle: "实时电量与充电状态", icon: "battery.100.bolt") {
                LiveBatteryCard()
            }
        case .widgets:
            SapphireCard(title: "槽位实时值", subtitle: "开关对应的真实数据预览", icon: "rectangle.grid.2x2") {
                LiveWidgetPreviewCard()
            }
        case .dock:
            SapphireCard(title: "当前系统设置", subtitle: "真实读取 com.apple.dock", icon: "dock.rectangle") {
                DockStateCard()
            }
        case .mouse:
            SapphireCard(title: "当前输入偏好", subtitle: "真实读取 NSGlobalDomain", icon: "mouse") {
                InputStateCard()
            }
        case .snapZones, .systemEnhance:
            SapphireCard(title: "窗口状态", subtitle: "实时读取 WindowServer", icon: "rectangle.on.rectangle") {
                WindowStateCard()
            }
        default:
            EmptyView()
        }
    }

    // MARK: State

    @StateObject private var runtime = FeatureRuntime.shared
    @ObservedObject private var account = AccountService.shared
    @ObservedObject private var update = UpdateChecker.shared
    @ObservedObject private var permissions = Permissions.shared
    @AppStorage(DefaultsKey.panelOpacity.rawValue) private var opacity: Double = 1.0
    @AppStorage(DefaultsKey.showAnimations.rawValue) private var showAnimations = true
    @AppStorage(DefaultsKey.menuBarDividerWidth.rawValue) private var dividerWidth: Double = 20
    @AppStorage("lantern.appLanguage") private var language: AppLanguage = .simplifiedChinese
    @ObservedObject private var menuBarHider = MenuBarHiderService.shared
    /// Live, persisted notch appearance — every control here maps to a real
    /// morph/geometry/spring input (see NotchAppearance.swift).
    @ObservedObject private var notch = NotchAppearance.shared

    /// Developer/owner full access — unconditional on the owner's own machine.
    /// This is the user's own build, so no license/keychain/account state may
    /// gate a page. Defaults to true; an explicit opt-out is available via
    /// `lantern.developerUnlock=false` only for demonstrating Sapphire's
    /// paid-lock appearance. Nothing is cracked — no Sapphire service is used.
    private var developerUnlocked: Bool {
        UserDefaults.standard.object(forKey: "lantern.developerUnlock") as? Bool ?? true
    }

    @State private var accountTab: AccountTab = .overview
    @State private var signInName = ""
    @State private var signInEmail = ""
    @State private var licenseInput = ""
    @State private var isRefreshing = false
}

private enum AccountTab: String, CaseIterable {
    case overview = "概览"
    case billing = "账单设置"
    case feedback = "优先反馈"
    case account = "账户"
}

// MARK: - Sidebar row

private struct SidebarRow: View {
    let page: SapphirePage
    let isSelected: Bool
    var unlocked: Bool = false
    let action: () -> Void

    private var locked: Bool { page.isPaidLocked(unlocked: unlocked) }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(page.tileColor.opacity(0.95))
                    Image(systemName: page.icon)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.white)
                }
                .frame(width: 24, height: 24)

                Text(page.title)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(isSelected ? .white : .white.opacity(0.82))
                    .lineLimit(1)

                if let badge = page.badge {
                    Text(badge)
                        .font(.system(size: 8, weight: .semibold))
                        .foregroundStyle(.orange)
                        .padding(.horizontal, 4)
                        .padding(.vertical, 1)
                        .background(Color.orange.opacity(0.16))
                        .clipShape(Capsule())
                }

                Spacer(minLength: 2)

                if locked {
                    Image(systemName: "lock.fill")
                        .font(.system(size: 9))
                        .foregroundStyle(.white.opacity(0.35))
                }
            }
            .padding(.horizontal, 10)
            .frame(height: 34)
            .background(isSelected ? Color.blue : Color.clear)
            .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 12)
        .help(locked ? "\(page.title) · 付费功能" : page.title)
    }
}

// MARK: - Content primitives

private struct SapphireCard<Content: View>: View {
    let title: String
    let subtitle: String
    let icon: String
    let content: Content

    init(title: String, subtitle: String, icon: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.subtitle = subtitle
        self.icon = icon
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.75))
                Text(title)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.9))
                Spacer()
            }
            Text(subtitle)
                .font(.system(size: 11))
                .foregroundStyle(.white.opacity(0.48))

            Divider().background(Color.white.opacity(0.10))

            content
        }
        .padding(16)
        .background(Color.white.opacity(0.065))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(Color.white.opacity(0.10), lineWidth: 0.5)
        )
    }
}

private struct SapphireFeatureList: View {
    let features: [AppFeature]

    var body: some View {
        LazyVStack(spacing: 8) {
            ForEach(features, id: \.self) { feature in
                FeatureRow(feature: feature)
            }
        }
    }
}

/// Slider row used across the Appearance page. Fires `onChanged` after each
/// drag so the notch engine can apply the value live.
private struct AppearanceSliderRow: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let step: Double
    var unit: String = ""
    var onChanged: (() -> Void)? = nil

    private var displayValue: String {
        if step < 1 { return String(format: "%.\(step < 0.05 ? 2 : 1)f", value) + unit }
        return "\(Int(value))\(unit)"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(title).font(.system(size: 14))
                Spacer()
                Text(displayValue)
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.55))
            }
            Slider(value: $value, in: range, step: step)
                .onChange(of: value) { _, _ in onChanged?() }
        }
        .padding(.vertical, 4)
    }
}

private struct AppearancePickerRow: View {
    let title: String
    let detail: String
    @Binding var isOn: Bool
    var onChanged: (() -> Void)? = nil

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 14))
                Text(detail).font(.system(size: 11)).foregroundStyle(.white.opacity(0.48))
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            Toggle("", isOn: $isOn).toggleStyle(.switch).labelsHidden()
                .onChange(of: isOn) { _, _ in onChanged?() }
        }
        .padding(.vertical, 6)
    }
}

private struct SapphireToggleRow: View {
    let title: String
    let detail: String
    @Binding var isOn: Bool

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 14))
                Text(detail).font(.system(size: 11)).foregroundStyle(.white.opacity(0.48))
            }
            Spacer()
            Toggle("", isOn: $isOn).toggleStyle(.switch).labelsHidden()
        }
        .padding(.vertical, 6)
    }
}

private struct QuickLinkRow: View {
    let title: String
    let detail: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.system(size: 14, weight: .medium)).foregroundStyle(.white)
                    Text(detail).font(.system(size: 11)).foregroundStyle(.white.opacity(0.48))
                }
                Spacer()
                Image(systemName: "chevron.right").foregroundStyle(.white.opacity(0.35))
            }
            .padding(.vertical, 8)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

private struct StatusTile: View {
    let title: String
    let value: String
    let color: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 5) {
                Circle().fill(color).frame(width: 7, height: 7)
                Text(title).font(.system(size: 11)).foregroundStyle(.white.opacity(0.55))
            }
            Text(value).font(.system(size: 18, weight: .semibold)).foregroundStyle(.white)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(Color.white.opacity(0.05))
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}

private struct SummaryTile: View {
    let title: String
    let value: String
    let detail: String
    let color: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 5) {
                Circle().fill(color).frame(width: 7, height: 7)
                Text(title).font(.system(size: 11)).foregroundStyle(.white.opacity(0.55))
            }
            Text(value).font(.system(size: 22, weight: .semibold)).foregroundStyle(.white)
            Text(detail).font(.system(size: 10)).foregroundStyle(.white.opacity(0.42)).lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(Color.white.opacity(0.05))
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}

private struct SapphireLockedPage: View {
    let page: SapphirePage

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 8) {
                Image(systemName: "lock.fill")
                    .foregroundStyle(.orange)
                Text("需要 Sapphire Ultra / Pro")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.white)
                Spacer()
            }
            .padding(14)
            .background(Color.orange.opacity(0.12))
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

            SapphireCard(title: page.title, subtitle: "此功能在 Sapphire 中为付费项", icon: page.icon) {
                Text("按照“除付费项外一模一样”的约定，Lantern 保留侧边栏条目与锁定图标，但不提供该功能的开关或模拟数据。")
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.55))
            }
        }
    }
}
