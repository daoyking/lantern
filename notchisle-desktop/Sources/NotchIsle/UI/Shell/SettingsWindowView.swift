// SettingsWindowView.swift — 设置窗口外壳（对齐 Sapphire 3.6 布局）
//
// 结构：左侧 250pt 侧边栏（搜索 + 账户 + 4 组信息架构），右侧 650pt 内容区。
// 尺寸、行距、控件列参考 docs/sapphire-shell-survey.md。

import SwiftUI

// MARK: - 页面定义

enum ShellGroup: String, CaseIterable {
    case top = ""
    case notch = "刘海区域"
    case content = "小组件与内容"
    case system = "系统与工具"
}

enum ShellPage: String, CaseIterable, Identifiable {
    // 第一组
    case overview, general, shortcuts, auth, agent, nearby, continuity
    // 第二组
    case appearance, widgets, live, appActivity, fileProgress, lockscreen, notifications, hud
    // 第三组
    case music, weather, calendar, sports, finance, battery, audio, bluetooth, quickCommands,
         fileshelf, notes, clipboard, mirror, caffeinate
    // 第四组
    case enhance, snapping, fractal, focus, applock, about

    var id: String { rawValue }

    var title: String {
        switch self {
        case .overview: return "概览"
        case .general: return "通用"
        case .shortcuts: return "键盘快捷键"
        case .auth: return "认证"
        case .agent: return "岛灵"
        case .nearby: return "附近共享"
        case .continuity: return "连续互通"
        case .appearance: return "外观"
        case .widgets: return "小组件"
        case .live: return "实时活动"
        case .appActivity: return "App 活动"
        case .fileProgress: return "文件操作进度"
        case .lockscreen: return "锁屏"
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
        case .quickCommands: return "快捷指令"
        case .fileshelf: return "文件暂存架"
        case .notes: return "便笺"
        case .clipboard: return "剪贴板"
        case .mirror: return "镜子"
        case .caffeinate: return "保持唤醒"
        case .enhance: return "系统增强"
        case .snapping: return "窗口分区"
        case .fractal: return "Fractal Windows"
        case .focus: return "专注时段"
        case .applock: return "应用锁"
        case .about: return "关于"
        }
    }

    var icon: String {
        switch self {
        case .overview: return "sparkles"
        case .general: return "gearshape"
        case .shortcuts: return "keyboard"
        case .auth: return "lock.laptopcomputer"
        case .agent: return "sparkle"
        case .nearby: return "shareplay"
        case .continuity: return "iphone.gen3.radiowaves.left.and.right"
        case .appearance: return "paintpalette"
        case .widgets: return "square.grid.2x2.fill"
        case .live: return "timer"
        case .appActivity: return "video.bubble.fill"
        case .fileProgress: return "arrow.down.circle.fill"
        case .lockscreen: return "lock.fill"
        case .notifications: return "bell"
        case .hud: return "macwindow.on.rectangle"
        case .music: return "music.note"
        case .weather: return "cloud.sun.fill"
        case .calendar: return "calendar"
        case .sports: return "sportscourt"
        case .finance: return "chart.line.uptrend.xyaxis"
        case .battery: return "battery.100"
        case .audio: return "waveform"
        case .bluetooth: return "macbook.and.ipad"
        case .quickCommands: return "square.grid.3x1.below.line.grid.1x2"
        case .fileshelf: return "tray.full.fill"
        case .notes: return "note.text"
        case .clipboard: return "list.clipboard"
        case .mirror: return "camera.fill"
        case .caffeinate: return "cup.and.saucer.fill"
        case .enhance: return "macwindow.on.rectangle"
        case .snapping: return "uiwindow.split.2x1"
        case .fractal: return "square.split.diagonal.2x2.fill"
        case .focus: return "moon.fill"
        case .applock: return "lock.shield.fill"
        case .about: return "info.circle"
        }
    }

    var group: ShellGroup {
        switch self {
        case .overview, .general, .shortcuts, .auth, .agent, .nearby, .continuity: return .top
        case .appearance, .widgets, .live, .appActivity, .fileProgress,
             .lockscreen, .notifications, .hud: return .notch
        case .music, .weather, .calendar, .sports, .finance, .battery, .audio,
             .bluetooth, .quickCommands, .fileshelf, .notes, .clipboard, .mirror, .caffeinate: return .content
        case .enhance, .snapping, .fractal, .focus, .applock, .about: return .system
        }
    }

    /// 尚未接入的页面：进入后显示说明，而不是假的开关。
    /// 前 6 个占位页（App 活动/文件进度/连续互通/镜子/Fractal/应用锁）与
    /// P0 的 5 个占位页（认证/附近共享/锁屏/音频/蓝牙）均已用公开 API
    /// 或已有真实服务补实，不再走占位分支。
    var placeholderText: String? {
        switch self {
        case .shortcuts:
            return "热键由「一圈即搜」等功能按需注册，暂未提供统一录制列表。"
        case .hud:
            return "音量/HUD 浮层由系统音量键与菜单动作触发，当前没有独立配置项。"
        case .quickCommands:
            return "快捷指令尚未接入 Apple Shortcuts；可用的即时动作见「概览」与菜单。"
        case .enhance:
            return "系统增强项已拆分到「窗口分区」「系统」等具体功能页，这里不再重复陈列。"
        default:
            return nil
        }
    }
}

// MARK: - 主视图

struct SettingsWindowView: View {
    @State private var page: ShellPage = .overview
    @State private var search = ""

    @AppStorage(DefaultsKey.panelOpacity.rawValue) private var panelOpacity: Double = 1.0
    @AppStorage(DefaultsKey.showAnimations.rawValue) private var showAnimations = true
    @AppStorage("notchisle.appLanguage") private var language: AppLanguage = .simplifiedChinese
    @AppStorage(DefaultsKey.islandTransitionStyle.rawValue) private var islandTransition = 1
    @AppStorage(DefaultsKey.islandHoverExpandEnabled.rawValue) private var islandHoverExpand = true
    @AppStorage(DefaultsKey.islandHoverExpandDelay.rawValue) private var islandHoverDelay: Double = 0.18
    @AppStorage(DefaultsKey.islandNoExpandWhenLocked.rawValue) private var noExpandWhenLocked = true
    @AppStorage(DefaultsKey.clipboardMaxItems.rawValue) private var clipboardMaxItems = 30
    @AppStorage(DefaultsKey.clipboardSyncEnabled.rawValue) private var clipboardSync = false
    @AppStorage(DefaultsKey.monitorRefreshInterval.rawValue) private var monitorInterval = 2

    @AppStorage(DefaultsKey.islandShowMusic.rawValue) private var showMusic = false
    @AppStorage(DefaultsKey.islandShowWeather.rawValue) private var showWeather = true
    @AppStorage(DefaultsKey.islandShowSports.rawValue) private var showSports = false
    @AppStorage(DefaultsKey.islandShowFinance.rawValue) private var showFinance = false
    @AppStorage(DefaultsKey.islandShowBattery.rawValue) private var showBattery = false
    @AppStorage(DefaultsKey.islandShowVolume.rawValue) private var showVolume = false
    @AppStorage(DefaultsKey.islandShowCPU.rawValue) private var showCPU = false
    @AppStorage(DefaultsKey.islandShowMemory.rawValue) private var showMemory = false
    @AppStorage(DefaultsKey.islandShowNetwork.rawValue) private var showNetwork = false
    @AppStorage(DefaultsKey.islandShowNextEvent.rawValue) private var showNextEvent = false
    @AppStorage(DefaultsKey.islandShowDate.rawValue) private var showDate = false
    @AppStorage(DefaultsKey.islandShowGemini.rawValue) private var showGemini = false

    @AppStorage(DefaultsKey.featureEnabledKey("focusMode")) private var focusEnabled = true
    @AppStorage(DefaultsKey.featureEnabledKey("windowSnap")) private var snapEnabled = true
    @AppStorage(DefaultsKey.featureEnabledKey("notesCapture")) private var notesEnabled = true
    @AppStorage(DefaultsKey.featureEnabledKey("fileShelf")) private var fileShelfEnabled = true
    @AppStorage(DefaultsKey.featureEnabledKey("clipboardHistory")) private var clipboardEnabled = true

    @ObservedObject private var permissions = Permissions.shared
    @ObservedObject private var update = UpdateChecker.shared
    @ObservedObject private var runtime = FeatureRuntime.shared

    private var filteredPages: [ShellPage] {
        let q = search.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return ShellPage.allCases }
        return ShellPage.allCases.filter { $0.title.localizedCaseInsensitiveContains(q) }
    }

    var body: some View {
        HStack(spacing: 0) {
            sidebar
                .frame(width: ShellMetrics.sidebarWidth)
            Rectangle().fill(Color.shellBorder).frame(width: 1)
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(Color.shellBackground)
        .frame(minWidth: ShellMetrics.minWindowSize.width,
               minHeight: ShellMetrics.minWindowSize.height)
    }

    // MARK: 侧边栏

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 0) {
            // 预留红绿灯按钮位置
            Color.clear.frame(height: 34)

            // 搜索
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 11))
                    .foregroundStyle(Color.shellTextTertiary)
                TextField("搜索设置", text: $search)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12))
            }
            .padding(.horizontal, 9)
            .frame(height: 28)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(Color.primary.opacity(0.06))
            )
            .padding(.horizontal, 13)

            // 账户卡
            HStack(spacing: 9) {
                ZStack {
                    Circle().fill(
                        LinearGradient(colors: [Color.shellAccent, Color.shellAccentAlt],
                                       startPoint: .topLeading, endPoint: .bottomTrailing))
                    Text("灵").font(.system(size: 13, weight: .semibold)).foregroundStyle(.white)
                }
                .frame(width: 32, height: 32)
                VStack(alignment: .leading, spacing: 1) {
                    Text("本机用户").font(.system(size: 12, weight: .medium))
                    Text("全功能已解锁").font(.system(size: 10)).foregroundStyle(Color.shellTextSecondary)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10)
            .frame(height: 46)
            .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color.primary.opacity(0.04)))
            .padding(.horizontal, 13)
            .padding(.top, 10)

            ScrollView {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(ShellGroup.allCases, id: \.rawValue) { group in
                        let pages = filteredPages.filter { $0.group == group }
                        if !pages.isEmpty {
                            if !group.rawValue.isEmpty {
                                Text(group.rawValue)
                                    .font(.system(size: 10.5, weight: .semibold))
                                    .foregroundStyle(Color.shellTextTertiary)
                                    .padding(.horizontal, 12)
                                    .padding(.top, 14)
                                    .padding(.bottom, 3)
                            }
                            ForEach(pages) { p in
                                Button {
                                    page = p
                                } label: {
                                    ShellSidebarRow(title: p.title, icon: p.icon, isSelected: page == p)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
                .padding(.horizontal, 8)
                .padding(.bottom, 12)
            }
            .padding(.top, 8)

            // 底部：退出
            HStack {
                Button {
                    NSApp.terminate(nil)
                } label: {
                    Text("退出").font(.system(size: 12))
                }
                .buttonStyle(.plain)
                .foregroundStyle(Color.shellTextSecondary)
                Spacer()
                Text("v\(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.1.0")")
                    .font(.system(size: 10))
                    .foregroundStyle(Color.shellTextTertiary)
            }
            .padding(.horizontal, 16)
            .frame(height: 40)
        }
        .background(Color.shellSidebar)
    }

    // MARK: 内容区

    private var content: some View {
        ScrollView {
            pageContent
                .frame(maxWidth: ShellMetrics.contentWidth, alignment: .leading)
                .padding(.leading, ShellMetrics.contentInset)
                .padding(.trailing, ShellMetrics.contentInset)
                .padding(.top, 24)
                .padding(.bottom, 40)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollIndicators(.automatic)
        .ignoresSafeArea(.container, edges: .top)
    }

    @ViewBuilder
    private var pageContent: some View {
        switch page {
        case .overview: overviewPage
        case .general: generalPage
        case .appearance: appearancePage
        case .widgets: widgetsPage
        case .live: livePage
        case .music: musicPage
        case .notifications: notificationsPage
        case .clipboard: clipboardPage
        case .battery: batteryPage
        case .caffeinate: caffeinatePage
        case .focus: focusPage
        case .snapping: snappingPage
        case .sports: sportsPage
        case .finance: financePage
        case .weather: weatherPage
        case .calendar: calendarPage
        case .notes: notesPage
        case .fileshelf: fileshelfPage
        case .agent: agentPage
        case .about: aboutPage
        // ── 用公开 API / 已有真实服务补实的页面 ──
        case .appActivity: LiveAppActivityContent()
        case .fileProgress: LiveFileProgressContent()
        case .continuity: LiveContinuityContent()
        case .mirror: LiveMirrorContent()
        case .fractal: LiveWindowOverviewContent()
        case .applock: LiveAppLockContent()
        // ── P0：功能已在菜单真实实现，补齐设置页接线 ──
        case .auth: LiveAuthContent()
        case .nearby: LiveNearbyShareContent()
        case .lockscreen: LiveLockScreenContent()
        case .audio: LiveAudioContent()
        case .bluetooth: LiveBluetoothContent()
        default:
            ShellPlaceholderPage(
                title: page.title,
                bodyText: page.placeholderText ?? "该页面尚未提供可调项。"
            )
        }
    }

    // MARK: 概览

    private var overviewPage: some View {
        VStack(alignment: .leading, spacing: 16) {
            ShellPageHeader(title: "概览", subtitle: "调一调灵屿的外观与行为，或者直接问岛灵。")

            ShellCard {
                HStack(spacing: 12) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(LinearGradient(colors: [Color.shellAccent, Color.shellAccentAlt],
                                                 startPoint: .topLeading, endPoint: .bottomTrailing))
                        Image(systemName: "sparkle").foregroundStyle(.white).font(.system(size: 16))
                    }
                    .frame(width: 38, height: 38)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("岛灵助手").font(.system(size: 13, weight: .semibold))
                        Text("用中文提问、执行工具、读取屏幕——全部本地优先。")
                            .font(.system(size: 11.5)).foregroundStyle(Color.shellTextSecondary)
                    }
                    Spacer()
                }
            }

            ShellNote(text: "灵屿默认解锁全部功能，没有订阅门控。所有开关即时生效，无需重启。")

            ShellSectionTitle(text: "快速设置")
            ShellCard(padding: 0) {
                VStack(spacing: 0) {
                    ShellToggleRow(title: "悬停展开", desc: "鼠标停留刘海后自动展开面板；快速滑过不会误触。",
                                   isOn: $islandHoverExpand)
                    if islandHoverExpand {
                        ShellSliderRow(title: "悬停延迟", desc: "停留多久后展开，越短越灵敏。",
                                       value: $islandHoverDelay, range: 0.1...0.6, step: 0.05,
                                       format: { String(format: "%.2f 秒", $0) })
                    }
                    ShellToggleRow(title: "显示动画", desc: "展开、收起与小组件切换时使用过渡动画。",
                                   isOn: $showAnimations, showDivider: false)
                }
                .padding(.horizontal, 16)
            }

            ShellNote(icon: "info.circle", text: "不透明度与动画手感在左侧「外观」页调整。")
        }
    }

    // MARK: 通用

    private var generalPage: some View {
        VStack(alignment: .leading, spacing: 16) {
            ShellPageHeader(title: "通用", subtitle: "语言、启动与刘海栏项目。")

            ShellSectionTitle(text: "语言")
            ShellCard(padding: 0) {
                VStack(spacing: 0) {
                    ShellRow(title: "App 语言", desc: "面板与设置界面的显示语言，切换后立即生效。") {
                        Picker("", selection: $language) {
                            ForEach(AppLanguage.allCases) { lang in
                                Text(lang.displayName).tag(lang)
                            }
                        }
                        .labelsHidden()
                        .frame(width: 180)
                        .onChange(of: language) { _, newValue in
                            AppLanguage.current = newValue
                        }
                    }
                }
                .padding(.horizontal, 16)
            }

            ShellSectionTitle(text: "行为")
            ShellCard(padding: 0) {
                VStack(spacing: 0) {
                    ShellToggleRow(title: "悬停时展开", desc: "鼠标移到刘海区域上方时自动展开面板。",
                                   isOn: $islandHoverExpand)
                    ShellToggleRow(title: "锁定时不展开", desc: "Mac 锁屏后忽略悬停与点击，避免误触。",
                                   isOn: $noExpandWhenLocked)
                    ShellSliderRow(title: "面板刷新间隔", desc: "CPU、内存等指标刷新频率。",
                                   value: Binding(
                                        get: { Double(monitorInterval) },
                                        set: { monitorInterval = Int($0) }
                                   ), range: 1...10, step: 1,
                                   format: { "\(Int($0))s" })
                }
                .padding(.horizontal, 16)
            }

            ShellSectionTitle(text: "刘海栏项目")
            ShellCard(padding: 0) {
                VStack(spacing: 0) {
                    ShellToggleRow(title: "音乐", desc: "展开时在舞台左侧显示正在播放。", isOn: $showMusic)
                    ShellToggleRow(title: "天气", desc: "显示当前气温与天气状况。", isOn: $showWeather)
                    ShellToggleRow(title: "下一个日程", desc: "显示最近一场会议的倒计时。", isOn: $showNextEvent)
                    ShellToggleRow(title: "体育", desc: "关注球队的比分与赛况。", isOn: $showSports)
                    ShellToggleRow(title: "财经", desc: "自选股与指数行情。", isOn: $showFinance, showDivider: false)
                }
                .padding(.horizontal, 16)
            }
        }
    }

    // MARK: 外观

    private var appearancePage: some View {
        VStack(alignment: .leading, spacing: 16) {
            ShellPageHeader(title: "外观", subtitle: "刘海面板的尺寸、透明度与动画。")

            ShellSectionTitle(text: "面板")
            ShellCard(padding: 0) {
                VStack(spacing: 0) {
                    ShellSliderRow(title: "不透明度", desc: nil, value: $panelOpacity,
                                   range: 0.5...1.0, step: 0.05, format: { "\(Int($0 * 100))%" })
                    ShellSegmentedRow(title: "动画方式", desc: "刘海展开/收起时的过渡手感。",
                                      options: IslandTransitionStyle.allCases.map(\.label),
                                      selection: $islandTransition)
                    ShellToggleRow(title: "显示动画", desc: nil, isOn: $showAnimations, showDivider: false)
                }
                .padding(.horizontal, 16)
            }

            ShellNote(icon: "paintpalette", text: "灵屿沿用系统外观：浅色模式下为浅灰面板，深色模式下为玻璃黑。")
        }
    }

    // MARK: 小组件

    private var widgetsPage: some View {
        VStack(alignment: .leading, spacing: 16) {
            ShellPageHeader(title: "小组件", subtitle: "选择刘海舞台上显示哪些小组件。")

            ShellCard(padding: 0) {
                VStack(spacing: 0) {
                    ShellToggleRow(title: "音乐", desc: "封面、歌名与播放控制。", isOn: $showMusic)
                    ShellToggleRow(title: "天气", desc: "气温、风速、湿度与城市。", isOn: $showWeather)
                    ShellToggleRow(title: "体育", desc: "关注球队的实时比分。", isOn: $showSports)
                    ShellToggleRow(title: "财经", desc: "自选股涨跌。", isOn: $showFinance)
                    ShellToggleRow(title: "下一个日程", desc: "最近一场会议的倒计时。", isOn: $showNextEvent, showDivider: false)
                }
                .padding(.horizontal, 16)
            }
        }
    }

    // MARK: 实时活动

    private var livePage: some View {
        VStack(alignment: .leading, spacing: 16) {
            ShellPageHeader(title: "实时活动", subtitle: "刘海两侧的常驻与临时活动。")

            ShellCard(padding: 0) {
                VStack(spacing: 0) {
                    ShellToggleRow(title: "电池", desc: "展开面板与刘海栏显示电量（菜单栏也有，不常驻刘海）。", isOn: $showBattery)
                    ShellToggleRow(title: "音量", desc: "调节音量时短暂显示。", isOn: $showVolume)
                    ShellToggleRow(title: "日期", desc: "展开面板的时钟下显示完整日期。", isOn: $showDate)
                    ShellToggleRow(title: "CPU", desc: "占用率超过 80% 时才在刘海浮现。", isOn: $showCPU)
                    ShellToggleRow(title: "内存", desc: "占用率超过 85% 时才在刘海浮现。", isOn: $showMemory)
                    ShellToggleRow(title: "网络", desc: "下行超过 100KB/s 时才显示速率。", isOn: $showNetwork, showDivider: false)
                }
                .padding(.horizontal, 16)
            }
        }
    }

    // MARK: 音乐

    private var musicPage: some View {
        VStack(alignment: .leading, spacing: 16) {
            ShellPageHeader(title: "音乐", subtitle: "读取系统正在播放的内容，并在刘海舞台上展示。")

            ShellCard(padding: 0) {
                VStack(spacing: 0) {
                    ShellToggleRow(title: "显示音乐小组件", desc: "展开面板时显示封面、标题与进度。", isOn: $showMusic, showDivider: false)
                }
                .padding(.horizontal, 16)
            }

            ShellNote(icon: "music.note", text: "音乐信息来自系统 Now Playing（Spotify、Apple Music 等），无需额外授权。")
        }
    }

    // MARK: 通知

    private var notificationsPage: some View {
        VStack(alignment: .leading, spacing: 16) {
            ShellPageHeader(title: "通知", subtitle: "系统通知与验证码识别。")

            ShellCard(padding: 0) {
                VStack(spacing: 0) {
                    ShellRow(title: "启用通知",
                             desc: permissions.isGranted(.notifications)
                                ? "已授权，计时器与专注结束时会提醒你。"
                                : "需要授权后才能发送提醒。") {
                        if permissions.isGranted(.notifications) {
                            Text("已授权").font(.system(size: 12)).foregroundStyle(.green)
                        } else {
                            Button("授权") { permissions.request(.notifications) }
                                .controlSize(.small)
                        }
                    }
                }
                .padding(.horizontal, 16)
            }
        }
    }

    // MARK: 剪贴板

    private var clipboardPage: some View {
        VStack(alignment: .leading, spacing: 16) {
            ShellPageHeader(title: "剪贴板", subtitle: "保留最近的复制内容，随时取回。")

            ShellCard(padding: 0) {
                VStack(spacing: 0) {
                    ShellToggleRow(title: "启用剪贴板历史", desc: "在面板中保留最近复制的内容。",
                                   isOn: $clipboardEnabled)
                    ShellStepperRow(title: "保留条数", desc: "超出后自动丢弃最旧的记录。",
                                    value: $clipboardMaxItems, range: 5...200, unit: "条")
                    ShellToggleRow(title: "跨设备同步", desc: "通过附近共享在你的设备间同步剪贴板。",
                                   isOn: $clipboardSync, showDivider: false)
                }
                .padding(.horizontal, 16)
            }
        }
    }

    // MARK: 电池

    private var batteryPage: some View {
        VStack(alignment: .leading, spacing: 16) {
            ShellPageHeader(title: "电池", subtitle: "在刘海与面板内查看电量与健康度。")

            ShellCard(padding: 0) {
                VStack(spacing: 0) {
                    ShellToggleRow(title: "在刘海显示电量", desc: "充电或低电量时自动出现。", isOn: $showBattery, showDivider: false)
                }
                .padding(.horizontal, 16)
            }
        }
    }

    // MARK: 保持唤醒

    private var caffeinatePage: some View {
        VStack(alignment: .leading, spacing: 16) {
            ShellPageHeader(title: "保持唤醒", subtitle: "在演示、下载或导出时，用 IOPMAssertion 阻止系统休眠。")

            ShellCard(padding: 0) {
                VStack(spacing: 0) {
                    ShellRow(title: "阻止休眠", desc: runtime.isActive(.keepAwake)
                        ? "已持有电源断言，Mac 不会因闲置自动睡眠。"
                        : "未启用，系统按正常策略休眠。") {
                        Toggle("", isOn: Binding(
                            get: { runtime.isActive(.keepAwake) },
                            set: { _ in runtime.toggle(.keepAwake) }
                        ))
                        .toggleStyle(.switch)
                        .labelsHidden()
                        .controlSize(.small)
                    }
                }
                .padding(.horizontal, 16)
            }

            ShellNote(icon: "cup.and.saucer", text: "开启即调用系统 IOPMAssertion（与 `caffeinate` 命令同源），关闭或退出应用时自动释放。电池供电时仍可能被系统强制睡眠。")
        }
    }

    // MARK: 专注

    private var focusPage: some View {
        VStack(alignment: .leading, spacing: 16) {
            ShellPageHeader(title: "专注时段", subtitle: "番茄钟与专注统计。")

            ShellCard(padding: 0) {
                VStack(spacing: 0) {
                    ShellToggleRow(title: "启用专注时段", desc: "专注进行时在舞台右侧显示剩余时间。",
                                   isOn: $focusEnabled)
                }
                .padding(.horizontal, 16)
            }
        }
    }

    // MARK: 窗口分区

    private var snappingPage: some View {
        VStack(alignment: .leading, spacing: 16) {
            ShellPageHeader(title: "窗口分区", subtitle: "把窗口拖到屏幕边缘或角落，自动排成半屏、四分之一屏。")

            ShellCard(padding: 0) {
                VStack(spacing: 0) {
                    ShellToggleRow(title: "启用窗口分区", desc: "拖动窗口到边缘时显示吸附预览。",
                                   isOn: $snapEnabled)
                }
                .padding(.horizontal, 16)
            }

            ShellNote(icon: "keyboard", text: "快捷键：⌃⌥ + 方向键 将当前窗口贴到对应边缘；⌃⌥⇧ + 方向键 贴到角落。")
        }
    }

    // MARK: 体育

    private var sportsPage: some View {
        VStack(alignment: .leading, spacing: 16) {
            ShellPageHeader(title: "体育", subtitle: "关注球队，比分变化时在刘海弹出。")

            ShellCard(padding: 0) {
                VStack(spacing: 0) {
                    ShellToggleRow(title: "在刘海显示体育", desc: "有比赛时显示比分与时间。", isOn: $showSports)
                    ShellRow(title: "数据来源", desc: "TheSportsDB（免费）与 ESPN 公开记分牌。") {
                        Text("已连接").font(.system(size: 12)).foregroundStyle(.green)
                    }
                }
                .padding(.horizontal, 16)
            }
        }
    }

    // MARK: 财经

    private var financePage: some View {
        VStack(alignment: .leading, spacing: 16) {
            ShellPageHeader(title: "财经", subtitle: "自选股与指数行情。")

            ShellCard(padding: 0) {
                VStack(spacing: 0) {
                    ShellToggleRow(title: "在刘海显示财经", desc: "开盘时段显示自选涨跌。", isOn: $showFinance)
                    ShellRow(title: "行情来源", desc: "腾讯财经（A 股 / 港股 / 美股）。") {
                        Text("已连接").font(.system(size: 12)).foregroundStyle(.green)
                    }
                }
                .padding(.horizontal, 16)
            }
        }
    }

    // MARK: 天气

    private var weatherPage: some View {
        VStack(alignment: .leading, spacing: 16) {
            ShellPageHeader(title: "天气", subtitle: "当前城市的气温、风速与湿度。")

            ShellCard(padding: 0) {
                VStack(spacing: 0) {
                    ShellToggleRow(title: "在刘海显示天气", desc: "悬停或展开时显示天气小组件。", isOn: $showWeather, showDivider: false)
                }
                .padding(.horizontal, 16)
            }
        }
    }

    // MARK: 日历

    private var calendarPage: some View {
        VStack(alignment: .leading, spacing: 16) {
            ShellPageHeader(title: "日历", subtitle: "下一个日程与会议倒计时。")

            ShellCard(padding: 0) {
                VStack(spacing: 0) {
                    ShellToggleRow(title: "下一个日程", desc: "在刘海左侧显示最近会议的倒计时。", isOn: $showNextEvent, showDivider: false)
                }
                .padding(.horizontal, 16)
            }
        }
    }

    // MARK: 便笺

    private var notesPage: some View {
        VStack(alignment: .leading, spacing: 16) {
            ShellPageHeader(title: "便笺", subtitle: "把临时想法钉在刘海旁边。")

            ShellCard(padding: 0) {
                VStack(spacing: 0) {
                    ShellToggleRow(title: "启用便笺", desc: "在刘海栏点击便笺图标即可新建或查看。",
                                   isOn: $notesEnabled, showDivider: false)
                }
                .padding(.horizontal, 16)
            }
        }
    }

    // MARK: 文件暂存架

    private var fileshelfPage: some View {
        VStack(alignment: .leading, spacing: 16) {
            ShellPageHeader(title: "文件暂存架", subtitle: "把文件拖到刘海，稍后再取。")

            ShellCard(padding: 0) {
                VStack(spacing: 0) {
                    ShellToggleRow(title: "启用文件暂存架", desc: "拖入文件后在刘海栏显示数量，点击展开。",
                                   isOn: $fileShelfEnabled, showDivider: false)
                }
                .padding(.horizontal, 16)
            }
        }
    }

    // MARK: 岛灵

    private var agentPage: some View {
        VStack(alignment: .leading, spacing: 16) {
            ShellPageHeader(title: "岛灵", subtitle: "内置于刘海的智能助手：豆包为主，本地 Ollama 自动回落。")

            ShellCard(padding: 0) {
                VStack(spacing: 0) {
                    ShellToggleRow(title: "在刘海显示岛灵", desc: "展开面板后可从刘海栏打开对话。", isOn: $showGemini)
                    ShellRow(title: "模型", desc: "云端：豆包 doubao-seed-2-1-lite；本地：qwen2.5:3b。") {
                        Text(IslandAgentService.shared.providerLabel)
                            .font(.system(size: 11.5))
                            .foregroundStyle(Color.shellTextSecondary)
                    }
                }
                .padding(.horizontal, 16)
            }

            ShellNote(icon: "lock.shield", text: "API Key 只从环境变量、钥匙串或本地临时文件读取，不写入偏好设置，也不会上传到任何服务器。")
        }
    }

    // MARK: 关于

    private var aboutPage: some View {
        VStack(alignment: .leading, spacing: 16) {
            ShellPageHeader(title: "关于", subtitle: "灵屿 NotchIsle — 中文的刘海工作台。")

            ShellCard(padding: 0) {
                VStack(spacing: 0) {
                    ShellRow(title: "版本", desc: nil) {
                        Text("0.1.0").font(.system(size: 12).monospacedDigit())
                    }
                    ShellRow(title: "构建号", desc: nil) {
                        Text("\(Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1")")
                            .font(.system(size: 12).monospacedDigit())
                    }
                    ShellRow(title: "检查更新", desc: "从 GitHub Releases 获取最新版本。") {
                        Button("检查") { UpdateChecker.shared.checkForUpdate() }
                            .controlSize(.small)
                    }
                    ShellRow(title: "开源许可", desc: "GPL-3.0，源码公开。", showDivider: false) {
                        Text("GPL-3.0").font(.system(size: 11.5)).foregroundStyle(Color.shellTextSecondary)
                    }
                }
                .padding(.horizontal, 16)
            }
        }
    }
}
