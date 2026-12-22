// DynamicIslandView.swift — the island's face, Sapphire-style
//
// Idle state is a plain black slab matching the hardware notch — no
// content, no shadow, so it blends in as "the original notch".
//
// Expanded state follows Sapphire's notch-hub language: one glass card
// (ultraThinMaterial under a black veil, continuous 20pt corners) with a
// **hero zone** right below the notch — the music player when something
// plays, otherwise a large clock — and a scrolling chip row of live
// metrics beneath. Chips are the Sapphire widget-card primitive: small
// translucent rounded rectangles, icon + value, spring animations.

import SwiftUI

struct DynamicIslandFace: View {
    @ObservedObject var service: DynamicIslandService
    // Owns the music controller reactively — without observing it, the
    // face would only refresh track changes on the 1s metric tick.
    @ObservedObject var music: MusicControllerService
    // Calendar next-event slot: observed so a fresh reading repaints it.
    @ObservedObject var calendar: CalendarService
    // Quick timer: observed so the countdown repaints on the 1s metric tick.
    @ObservedObject var timer: QuickTimerService
    @ObservedObject var gemini: GeminiLiveService
    @ObservedObject var focus: FocusService
    // 赛事实况 / 行情（观察以便数据到达即重绘 chip 与 section）
    @ObservedObject var sports: SportsLiveService
    @ObservedObject var finance: FinanceWidgetService
    @AppStorage(DefaultsKey.islandShowTime.rawValue) private var showTime = true
    @AppStorage(DefaultsKey.islandShowDate.rawValue) private var showDate = false
    @AppStorage(DefaultsKey.islandShowWeather.rawValue) private var showWeather = true
    @AppStorage(DefaultsKey.islandShowMusic.rawValue) private var showMusic = false
    @AppStorage(DefaultsKey.islandShowNextEvent.rawValue) private var showNextEvent = false
    @AppStorage(DefaultsKey.islandShowGemini.rawValue) private var showGemini = false
    // 赛事实况 / 行情小组件槽位（30s 数据轮询由 DynamicIslandService.refresh 驱动）
    @AppStorage(DefaultsKey.islandShowSports.rawValue) private var showSports = false
    @AppStorage(DefaultsKey.islandShowFinance.rawValue) private var showFinance = false
    // Timer slot follows the quickTimer feature toggle, not a dedicated key.
    @AppStorage(DefaultsKey.featureEnabledKey("quickTimer")) private var showTimer = false
    // Focus slot likewise follows the focusMode feature toggle.
    @AppStorage(DefaultsKey.featureEnabledKey("focusMode")) private var showFocus = false
    @AppStorage(DefaultsKey.islandShowVolume.rawValue) private var showVolume = false
    @AppStorage(DefaultsKey.islandShowCPU.rawValue) private var showCPU = true
    @AppStorage(DefaultsKey.islandShowMemory.rawValue) private var showMemory = true
    @AppStorage(DefaultsKey.islandShowBattery.rawValue) private var showBattery = true
    @AppStorage(DefaultsKey.islandShowNetwork.rawValue) private var showNetwork = true
    // 展开动画方式 / 开关（外观页可选，改后立即作用到 morph）
    @AppStorage(DefaultsKey.islandTransitionStyle.rawValue) private var transitionStyle = 1
    @AppStorage(DefaultsKey.showAnimations.rawValue) private var animationsOn = true
    // 展开态背景不透明度（外观页可调）；闭合态保持 0.95 纯黑以贴合硬件刘海。
    @AppStorage(DefaultsKey.panelOpacity.rawValue) private var panelOpacity = 1.0

    private var morphAnimation: Animation? {
        guard animationsOn else { return nil }
        return (IslandTransitionStyle(rawValue: transitionStyle) ?? .slide).open
    }

    private enum IslandSlot { case nextEvent, timer, focus, gemini, sports, finance, volume, cpu, memory, battery, network }

    init(service: DynamicIslandService) {
        self.service = service
        // AppDelegate creates the controller at registration time; tests
        // may run without it, so fall back to a throwaway instance.
        _music = ObservedObject(wrappedValue: MusicControllerService.shared
            ?? MusicControllerService(feature: .musicPlayPause))
        _calendar = ObservedObject(wrappedValue: CalendarService.shared)
        _timer = ObservedObject(wrappedValue: QuickTimerService.shared)
        _focus = ObservedObject(wrappedValue: FocusService.shared)
        _gemini = ObservedObject(wrappedValue: GeminiLiveService.shared)
        _sports = ObservedObject(wrappedValue: SportsLiveService.shared)
        _finance = ObservedObject(wrappedValue: FinanceWidgetService.shared)
    }

    /// First line of the live/last Gemini reply for the island chip.
    private var replySnippet: String {
        let raw = gemini.streamingReply.isEmpty ? (gemini.lastReply ?? "") : gemini.streamingReply
        let line = raw.split(separator: "\n").first.map(String.init) ?? raw
        return line.isEmpty ? L("island.gemini", "Gemini") : line
    }

    /// Music owns the hero zone when it plays and the island shows it.
    private var musicHeroActive: Bool {
        showMusic && music.trackTitle != nil
    }

    private var enabledSlots: [IslandSlot] {
        var slots: [IslandSlot] = []
        // Time / date / weather live on the IDLE wing, not in the expanded
        // hub (user request) — the hero clock already covers time+date there.
        if showNextEvent, calendar.nextEvent != nil { slots.append(.nextEvent) }
        if showTimer, timer.endAt != nil { slots.append(.timer) }
        if showFocus, focus.endAt != nil { slots.append(.focus) }
        if showGemini, gemini.isOpen { slots.append(.gemini) }
        if showSports, sports.chipMatch != nil { slots.append(.sports) }
        if showFinance, !finance.quotes.isEmpty { slots.append(.finance) }
        if showVolume, service.volumePercent >= 0 { slots.append(.volume) }
        if showCPU { slots.append(.cpu) }
        if showMemory { slots.append(.memory) }
        if showBattery, service.batteryPercent >= 0 { slots.append(.battery) }
        if showNetwork { slots.append(.network) }
        return slots
    }

    var body: some View {
        ZStack(alignment: .top) {
            // Compact = solid black (the notch illusion). Expanded = one
            // Sapphire glass card with continuous corners.
            ZStack {
                if service.expanded {
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .fill(.ultraThinMaterial)
                }
                // Sapphire 的玻璃卡：材质打底 + 深色罩（不完全压死，
                // 留一点材质的透光层次），细白描边只出现在展开态。
                RoundedRectangle(cornerRadius: service.expanded ? 20 : 0, style: .continuous)
                    .fill(Color.black.opacity(service.expanded ? 0.82 * panelOpacity : 0.95))
            }
            .overlay(
                RoundedRectangle(cornerRadius: service.expanded ? 20 : 0, style: .continuous)
                    .stroke(service.expanded ? Color.white.opacity(0.12) : .clear, lineWidth: 1)
            )
            // The real notch casts no shadow — only the expanded state
            // floats above the menu bar and gets one.
            .shadow(color: service.expanded ? .black.opacity(0.35) : .clear,
                    radius: 6, y: 2)

            if service.expanded {
                // 图标排与展开内容包在同一棵树里 —— 独立 overlay 的
                // 条件内容会在展开动画期间二次换树，同样触发 AppKit
                // 约束循环崩溃；单次树替换 + 内部静态子树是安全形态。
                // 设置入口 = 图标排左翼第一个齿轮（Sapphire 同款位置）。
                ZStack(alignment: .top) {
                    expandedContent
                    islandBarStrip
                }
            } else {
                idleWing
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { service.islandClicked() }
        // Hover 交互：滑入开始意图计时（设置里可调），滑出进入宽限；
        // 状态机在 service 里，视图只转发事件。
        .onHover { hovering in service.hoverChanged(hovering) }
        .contextMenu {
            Button(L("island.openPanel", "打开灵屿面板")) {
                NotificationCenter.default.post(name: .lanternTogglePanel, object: nil)
            }
            Button(L("island.settings", "设置…")) {
                NotificationCenter.default.post(name: .notchisleOpenSettings, object: nil)
            }
        }
        // 齿轮/图标排/展开内容已全部并入上方 ZStack 同树渲染。
        .animation(morphAnimation, value: service.expanded)
    }

    // MARK: - Idle: clock wings (time on the left, date + weather on the right)

    private var islandBarStrip: some View {
        HStack(spacing: 0) {
            islandBarIcon("gearshape") {
                NotificationCenter.default.post(name: .notchisleOpenSettings, object: nil)
            }
            islandBarIcon("tray.full") {
                NotificationCenter.default.post(name: .lanternTogglePanel, object: nil)
            }
            islandBarIcon("note.text") {
                NotificationCenter.default.post(name: .lanternTogglePanel, object: nil)
            }
            islandBarIcon("clipboard") {
                NotificationCenter.default.post(name: .lanternTogglePanel, object: nil)
            }
            islandBarIcon("scope") {
                FocusService.shared.setRunning(FocusService.shared.endAt == nil)
            }
            Spacer(minLength: 0)
            Color.clear.frame(width: DynamicIslandService.compactSize.width - 28)
            Spacer(minLength: 0)
            // 右翼状态列：音量 / 电量胶囊 / 天气（纯状态展示）。
            islandBarSymbol(service.volumeMuted ? "speaker.slash.fill" : "speaker.wave.2.fill",
                            tint: service.volumeMuted ? .orange : .white.opacity(0.6))
            IslandBatteryView(level: Int(service.batteryPercent),
                              charging: service.batteryCharging)
                .equatable()
                .padding(.horizontal, 5)
            if let code = service.weatherCode {
                islandBarSymbol(IslandWeatherService.symbol(for: code),
                                tint: .cyan.opacity(0.8))
            }
        }
        .padding(.horizontal, 12)
        .frame(height: DynamicIslandService.notchHeight - 4, alignment: .center)
        .allowsHitTesting(true)
    }

    /// 刘海栏图标排：可点功能图标（24×24 命中区，10pt 图标）。
    private func islandBarIcon(_ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 10, weight: .medium))
                .foregroundColor(.white.opacity(0.6))
                .frame(width: 24, height: 20)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    /// 刘海栏图标排：纯状态符号。
    private func islandBarSymbol(_ symbol: String, tint: Color) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 9.5, weight: .medium))
            .foregroundColor(tint)
            .frame(width: 18, height: 20)
    }

    /// The idle slab flanks the hardware notch with one wing each side:
    /// time lives alone on the left, metrics on the right — visually
    /// balanced around the notch instead of crowding one corner.
    ///
    /// Sapphire 翼条视觉纪律：**正常态一律单色白（不同透明度分层）**，
    /// 颜色只在语义异常时出现（CPU 过载橙/红、低电红、充电绿）。
    /// Idle 三层信息架构（glanceable + contextual）：
    ///  · 常驻层：时间（唯一视觉锚点，19pt）+ 天气 + 电量 —— 封顶 3 项
    ///  · 情境层：CPU / 内存 / 网速仅在越界时浮现，平时完全不占空间
    ///  · 活动层：音乐 / 计时器 / 日程临近时由 chip 抢占（展开态的舞台/hero）
    /// 视觉纪律：正常态单色白，语义色只在异常时出现；无意义图标一律不占空间。
    private var idleWing: some View {
        HStack(spacing: 0) {
            // 左翼：时间主角 + 异常才显的诊断指标
            HStack(spacing: 11) {
                if showTime {
                    Text(Self.timeFormatter.string(from: service.now))
                        .font(.system(size: 19, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundColor(.white)
                }
                // 焦点 chip：一次最多一个，异常优先、活动次之（避免拥挤）
                idleFocusChip
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, 16)
            .contentShape(Rectangle())
            .onTapGesture { service.islandClicked() }

            // 中间仅真刘海才让位；无刘海屏/外接屏改为紧凑弹性间距。
            // 宽度统一走 idleCentreGap，与单元测试共用同一套判断逻辑。
            if DynamicIslandService.hasHardwareNotch {
                Color.clear.frame(width: DynamicIslandService.idleCentreGap)
            } else {
                Spacer(minLength: DynamicIslandService.idleCentreGap)
            }

            // 右翼：天气 + 电量（常驻）；网速仅下载活跃时加入
            HStack(spacing: 11) {
                if showWeather, let temp = service.weatherTempC {
                    // 常驻层去掉 9.5pt 小图标，只留清晰的数值（放大到 12.5pt）
                    Text("\(Int(temp))°")
                        .font(.system(size: 12.5, weight: .medium, design: .rounded))
                        .monospacedDigit()
                        .foregroundColor(.white.opacity(0.92))
                }
                if enabledSlots.contains(.battery) { barChip(.battery) }
                if networkNeedsAttention { barChip(.network) }
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
            .padding(.trailing, 16)
            .contentShape(Rectangle())
            .onTapGesture { service.islandClicked() }
        }
        .animation(.snappy(duration: 0.3), value: service.weatherTempC)
    }

    // 情境层阈值：越界才显示，正常态完全隐藏（低熵、低频切换不会抖动布局）。
    private var cpuNeedsAttention: Bool {
        enabledSlots.contains(.cpu) && service.cpuPercent >= DynamicIslandService.IslandAttention.cpuPercent
    }
    private var memoryNeedsAttention: Bool {
        enabledSlots.contains(.memory) && service.memoryPercent >= DynamicIslandService.IslandAttention.memoryPercent
    }
    private var networkNeedsAttention: Bool {
        enabledSlots.contains(.network) && service.networkDownKBps >= DynamicIslandService.IslandAttention.networkDownKBps
    }

    /// 活动层：idle 一次只显示一个焦点 chip。优先级——异常指标 > 进行中的
    /// 活动（音乐/计时器/日程/专注）。这样默认态极简，有真实事件才抢占。
    @ViewBuilder
    private var idleFocusChip: some View {
        if cpuNeedsAttention {
            barChip(.cpu)
        } else if memoryNeedsAttention {
            barChip(.memory)
        } else if let activity = idleActivity {
            barChip(activity)
        }
    }

    /// idle 抢占用的最高优先级活动。音乐播放中优先级最高，其次计时器 /
    /// 专注 / 临近日程；都无活动则返回 nil（左翼只剩时间主角）。
    private var idleActivity: IslandSlot? {
        if musicHeroActive { return nil } // 音乐播放时走 hero 区，idle 不重复
        if showTimer, timer.endAt != nil { return .timer }
        if showFocus, focus.endAt != nil { return .focus }
        if showNextEvent, calendar.nextEvent != nil { return .nextEvent }
        if showGemini, gemini.isOpen { return .gemini }
        return nil
    }

    /// 刘海栏里的小指标：图标 + 数值，图标 9.5pt 白系、数值 11pt。
    private func barChip(_ slot: IslandSlot) -> some View {
        HStack(spacing: 4) {
            chipIcon(slot)
            chipValue(slot)
        }
        .lineLimit(1)
        .fixedSize()
    }

    // MARK: - Expanded: 横向舞台（音乐 / 天气 / 日历 / 专注）

    /// Sapphire 展开态是横向舞台：四块小组件并排**铺满卡宽**（实测
    /// x≈273–1316），不是排完留尾白。块宽按 Sapphire 栅格比例
    /// 音乐 287 / 天气 175 / 日历 229 / 专注 285 弹性分配。
    /// 宽度用已知常量直接算，不用 GeometryReader —— 展开动画期间
    /// GeometryReader 的逐帧尺寸回报会触发 AppKit "more Update
    /// Constraints passes than views" 约束循环（实测崩溃）。
    private var stageStrip: some View {
        // 可用宽 = 卡宽 1230 - 左缩进 128 - 右边距 4 - 3 条分隔线占位
        let available = DynamicIslandService.expandedWidth - 128 - 4 - 63
        let total: CGFloat = 287 + 175 + 229 + 285
        return HStack(alignment: .top, spacing: 0) {
            stageMusic.frame(width: available * 287 / total, alignment: .leading)
            stageDivider
            stageWeather.frame(width: available * 175 / total, alignment: .leading)
            stageDivider
            stageCalendar.frame(width: available * 229 / total, alignment: .leading)
            stageDivider
            stageFocus.frame(width: available * 285 / total, alignment: .leading)
        }
        .frame(height: DynamicIslandService.stageHeight - 8, alignment: .top)
        .padding(.leading, 128)
        .padding(.trailing, 4)
    }

    private var stageDivider: some View {
        Rectangle()
            .fill(Color.white.opacity(0.10))
            .frame(width: 1)
            .padding(.vertical, 6)
            .padding(.horizontal, 10)
    }

    /// 舞台块统一头部：小图标 + 小标题（Sapphire 卡片的组织感来源）。
    private func stageHeader(_ symbol: String, _ title: String, trailing: String? = nil) -> some View {
        HStack(spacing: 4) {
            Image(systemName: symbol)
                .font(.system(size: 8.5, weight: .medium))
                .foregroundColor(.white.opacity(0.5))
            Text(title)
                .font(.system(size: 9, weight: .semibold))
                .foregroundColor(.white.opacity(0.55))
            if let trailing {
                Spacer(minLength: 0)
                Text(trailing)
                    .font(.system(size: 9, weight: .medium))
                    .foregroundColor(.white.opacity(0.45))
            }
        }
    }

    // MARK: 音乐

    @ViewBuilder
    private var stageMusic: some View {
        VStack(alignment: .leading, spacing: 8) {
            stageHeader("music.note", L("island.stage.music", "音乐"))

            HStack(spacing: 9) {
                // 专辑封面：Music.app AppleScript 导出；拿不到则退回渐变占位。
                if let data = music.artworkData, let art = NSImage(data: data) {
                    Image(nsImage: art)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .frame(width: 34, height: 34)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                } else {
                    ZStack {
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(LinearGradient(colors: [Color(red: 0.36, green: 0.62, blue: 1.0),
                                                          Color(red: 0.75, green: 0.48, blue: 1.0)],
                                                 startPoint: .topLeading, endPoint: .bottomTrailing))
                        Image(systemName: "music.note")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(.white)
                    }
                    .frame(width: 34, height: 34)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(music.trackTitle ?? L("island.stage.noMusic", "未在播放"))
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(music.trackTitle == nil ? .white.opacity(0.45) : .white)
                        .lineLimit(1)
                    Text(music.trackArtist ?? L("island.stage.noMusicHint", "打开 Apple Music 或 Spotify"))
                        .font(.system(size: 10))
                        .foregroundColor(.white.opacity(0.5))
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }

            HStack(spacing: 8) {
                stageControl("backward.fill") { music.previousTrack() }
                stageControl(music.isPlaying ? "pause.fill" : "play.fill") { music.playPause() }
                stageControl("forward.fill") { music.nextTrack() }
                Spacer(minLength: 0)
            }
        }
    }

    private func stageControl(_ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 10, weight: .semibold))
                .foregroundColor(.white.opacity(0.8))
                .frame(width: 24, height: 24)
                .background(Circle().fill(Color.white.opacity(0.10)))
        }
        .buttonStyle(.plain)
    }

    // MARK: 天气

    @ViewBuilder
    private var stageWeather: some View {
        VStack(alignment: .leading, spacing: 6) {
            stageHeader("cloud.sun.fill", L("island.stage.weather", "天气"),
                        trailing: service.weatherCityName)

            HStack(alignment: .firstTextBaseline, spacing: 6) {
                if let temp = service.weatherTempC {
                    Text("\(Int(temp.rounded()))°")
                        .font(.system(size: 30, weight: .semibold, design: .rounded))
                        .foregroundColor(.white)
                } else {
                    Text("--°")
                        .font(.system(size: 30, weight: .semibold, design: .rounded))
                        .foregroundColor(.white.opacity(0.35))
                }
                if let code = service.weatherCode {
                    Image(systemName: IslandWeatherService.symbol(for: code))
                        .font(.system(size: 17))
                        .foregroundColor(.cyan)
                }
            }
            if let code = service.weatherCode {
                let cond = IslandWeatherService.condition(for: code)
                Text(L(cond.key, cond.english))
                    .font(.system(size: 10))
                    .foregroundColor(.white.opacity(0.55))
            } else {
                Text(showWeather ? L("island.stage.weatherWait", "正在获取天气…") : L("island.stage.weatherOff", "天气已在设置中关闭"))
                    .font(.system(size: 10))
                    .foregroundColor(.white.opacity(0.4))
            }
            // Sapphire 天气块的第二组数据：风速 / 湿度 / 体感。
            if service.weatherTempC != nil {
                HStack(spacing: 8) {
                    weatherMeta("wind", windText)
                    weatherMeta("drop.fill", humidityText)
                    weatherMeta("thermometer.medium", apparentText)
                }
            }
            Spacer(minLength: 0)
        }
    }

    private func weatherMeta(_ symbol: String, _ text: String?) -> some View {
        HStack(spacing: 3) {
            Image(systemName: symbol)
                .font(.system(size: 7.5, weight: .medium))
                .foregroundColor(.white.opacity(0.4))
            Text(text ?? "--")
                .font(.system(size: 9.5, weight: .medium))
                .monospacedDigit()
                .foregroundColor(.white.opacity(0.6))
        }
    }

    private var windText: String? {
        guard let wind = service.weatherWindKmh else { return nil }
        return "\(Int(wind.rounded())) km/h"
    }
    private var humidityText: String? {
        guard let humidity = service.weatherHumidity else { return nil }
        return "\(Int(humidity.rounded()))%"
    }
    private var apparentText: String? {
        guard let apparent = service.weatherApparentC else { return nil }
        return "\(L("island.stage.feelsLike", "体感")) \(Int(apparent.rounded()))°"
    }

    // MARK: 日历

    @ViewBuilder
    private var stageCalendar: some View {
        VStack(alignment: .leading, spacing: 6) {
            stageHeader("calendar", L("island.stage.calendar", "日历"),
                        trailing: Self.monthFormatter.string(from: service.now))

            HStack(spacing: 0) {
                ForEach(Array(Self.weekdaySymbols.enumerated()), id: \.offset) { index, day in
                    Text(day)
                        .font(.system(size: 8, weight: .medium))
                        .foregroundColor(.white.opacity(0.35))
                        .frame(maxWidth: .infinity)
                }
            }

            // 本周（周一起）日期，今天高亮
            HStack(spacing: 0) {
                ForEach(Array(Self.weekDates(from: service.now).enumerated()), id: \.offset) { _, date in
                    let isToday = Calendar.current.isDateInToday(date)
                    Text("\(Calendar.current.component(.day, from: date))")
                        .font(.system(size: isToday ? 12 : 10,
                                      weight: isToday ? .bold : .regular))
                        .foregroundColor(isToday ? .black : .white.opacity(0.65))
                        .frame(width: 20, height: 20)
                        .background(
                            Circle().fill(isToday ? Color.white : Color.clear)
                        )
                        .frame(maxWidth: .infinity)
                }
            }

            if let event = calendar.nextEvent {
                Text(event.title)
                    .font(.system(size: 9.5))
                    .foregroundColor(.white.opacity(0.5))
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
    }

    // MARK: 专注 / 计时

    @ViewBuilder
    private var stageFocus: some View {
        VStack(alignment: .leading, spacing: 0) {
            stageHeader("scope", L("island.stage.focus", "专注"))
                .padding(.bottom, 6)

            if focus.endAt != nil {
                focusRing(
                    progress: Double(focus.remainingSeconds) / Double(FocusService.sessionSeconds),
                    time: Self.countdown(seconds: focus.remainingSeconds),
                    title: L("island.stage.focusing", "专注进行中"),
                    subtitle: L("island.stage.focusLeft", "25 分钟一轮 · 剩 \(max(1, focus.remainingSeconds / 60)) 分"),
                    tint: .purple
                ) { focus.setRunning(false) }
            } else if timer.endAt != nil {
                focusRing(
                    progress: timer.totalSeconds > 0
                        ? Double(timer.remainingSeconds) / Double(timer.totalSeconds)
                        : 0,
                    time: Self.countdown(seconds: timer.remainingSeconds),
                    title: L("island.stage.timer", "计时进行中"),
                    subtitle: L("island.stage.timerLeft", "倒计时结束会响铃提醒"),
                    tint: .orange
                )
            } else {
                focusRing(
                    progress: 0,
                    time: "--:--",
                    title: L("island.stage.idle", "未在专注"),
                    subtitle: L("island.stage.idleHint", "点一下开始 25 分钟专注"),
                    tint: .white.opacity(0.28)
                ) { focus.setRunning(true) }
            }
            Spacer(minLength: 0)
        }
    }

    /// Sapphire 专注块是一个整卡按钮（实测 285×90）：46pt 进度环 + 文案
    /// 外包一张圆角卡，整卡可点（开始/停止专注）。
    private func focusRing(progress: Double,
                           time: String,
                           title: String,
                           subtitle: String,
                           tint: Color,
                           action: (() -> Void)? = nil) -> some View {
        HStack(alignment: .center, spacing: 10) {
            ZStack {
                Circle()
                    .stroke(Color.white.opacity(0.12), lineWidth: 3)
                Circle()
                    .trim(from: 0, to: min(1, max(0, progress)))
                    .stroke(tint, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Text(time)
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .foregroundColor(.white)
                    .monospacedDigit()
            }
            .frame(width: 46, height: 46)

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(.white.opacity(0.9))
                Text(subtitle)
                    .font(.system(size: 10))
                    .foregroundColor(.white.opacity(0.45))
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous)
            .fill(Color.white.opacity(0.07)))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
            .stroke(Color.white.opacity(0.06), lineWidth: 1))
        .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .onTapGesture { action?() }
    }

    private static func countdown(seconds: Int) -> String {
        let m = seconds / 60, s = seconds % 60
        return String(format: "%02d:%02d", m, s)
    }

    private static let monthFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_Hans_CN")
        f.dateFormat = "M月"
        return f
    }()

    private static let weekdaySymbols = ["一", "二", "三", "四", "五", "六", "日"]

    /// 本周一至周日（周一为一周起点）
    private static func weekDates(from date: Date) -> [Date] {
        var cal = Calendar(identifier: .gregorian)
        cal.firstWeekday = 2
        let start = cal.dateInterval(of: .weekOfYear, for: date)?.start ?? date
        return (0..<7).compactMap { cal.date(byAdding: .day, value: $0, to: start) }
    }

    // MARK: - Expanded: hero + chip row (Sapphire notch-hub layout)

    private var expandedContent: some View {
        VStack(spacing: 10) {
            stageStrip
            // 指标 chip 已移到刘海栏左右两翼（Sapphire 的「刘海栏项目」做法）。
            // 可选数据面板：仅在槽位开启且有数据时出现（高度由
            // DynamicIslandService.expandedSize 同步加高）。
            if showSports, !sports.panelMatches.isEmpty {
                sportsSection
            }
            if showFinance, !finance.quotes.isEmpty {
                financeSection
            }
        }
        // The hardware notch hides the top band at the screen's horizontal
        // centre — park the content just below it.
        .padding(.top, DynamicIslandService.notchHeight + 4)
        .padding(.bottom, 10)
        .padding(.horizontal, 14)
    }

    // MARK: - 赛事实况 section（今日赛程，最多 4 行）

    private var sportsSection: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 4) {
                Image(systemName: "sportscourt.fill")
                    .font(.system(size: 9))
                    .foregroundColor(.green)
                Text(L("island.sports.section", "今日赛程"))
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(.white.opacity(0.75))
                Spacer()
                if sports.loadState == .loading {
                    ProgressView().controlSize(.mini)
                }
            }
            ForEach(sports.panelMatches.prefix(4)) { match in
                HStack(spacing: 6) {
                    Text(match.state == .pre
                         ? (match.startTime.map { Self.matchTimeFormatter.string(from: $0) } ?? "")
                         : match.statusDetail)
                        .font(.system(size: 9, weight: .medium))
                        .foregroundColor(match.state == .live ? .red : .white.opacity(0.5))
                        .frame(width: 34, alignment: .leading)
                    Text("\(match.homeAbbr) \(match.homeScore.map(String.init) ?? "–") : \(match.awayScore.map(String.init) ?? "–") \(match.awayAbbr)")
                        .font(.system(size: 10, weight: .medium, design: .rounded))
                        .foregroundColor(.white.opacity(0.92))
                    Spacer()
                    Text(match.league)
                        .font(.system(size: 8))
                        .foregroundColor(.white.opacity(0.4))
                        .lineLimit(1)
                }
            }
        }
        .padding(.top, 2)
    }

    // MARK: - 行情小组件 section（自选列表 + 红涨绿跌 + sparkline）

    private var financeSection: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 4) {
                Image(systemName: "chart.line.uptrend.xyaxis")
                    .font(.system(size: 9))
                    .foregroundColor(.yellow)
                Text(L("island.finance.section", "自选行情"))
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(.white.opacity(0.75))
                Spacer()
                if finance.isPaused {
                    Text(L("island.finance.paused", "已暂停"))
                        .font(.system(size: 8))
                        .foregroundColor(.white.opacity(0.4))
                }
            }
            ForEach(finance.quotes.prefix(3)) { quote in
                HStack(spacing: 6) {
                    Text(quote.name)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundColor(.white.opacity(0.92))
                        .lineLimit(1)
                    if let values = finance.sparklines[quote.symbol], values.count >= 2 {
                        FinanceSparklineView(values: values, up: quote.trend == .up)
                            .frame(width: 44, height: 14)
                    }
                    Spacer()
                    Text(String(format: "%.2f", quote.price))
                        .font(.system(size: 10, design: .rounded))
                        .foregroundColor(.white.opacity(0.92))
                    Text(String(format: "%+.2f%%", quote.changePercent))
                        .font(.system(size: 10, weight: .semibold, design: .rounded))
                        // 中国习惯：红涨绿跌
                        .foregroundColor(quote.changePercent > 0 ? .red
                                          : quote.changePercent < 0 ? .green : .white)
                }
            }
        }
        .padding(.top, 2)
    }

    /// Hero zone: music player when playing, otherwise the big clock.
    @ViewBuilder
    private var hero: some View {
        if musicHeroActive {
            musicHero
        } else {
            clockHero
        }
    }

    private var musicHero: some View {
        VStack(spacing: 5) {
            Text(music.trackTitle ?? "")
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(.white)
                .lineLimit(1)
                .truncationMode(.middle)
            if let artist = music.trackArtist, !artist.isEmpty {
                Text(artist)
                    .font(.system(size: 10))
                    .foregroundColor(.white.opacity(0.6))
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            HStack(spacing: 22) {
                Button(action: music.previousTrack) {
                    Image(systemName: "backward.fill")
                        .font(.system(size: 12))
                        .foregroundColor(.white.opacity(0.8))
                }
                .buttonStyle(.plain)
                Button(action: music.playPause) {
                    Image(systemName: music.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(.white)
                        .frame(width: 34, height: 34)
                        .background(Circle().fill(Color.white.opacity(0.14)))
                }
                .buttonStyle(.plain)
                .animation(.spring(response: 0.3, dampingFraction: 0.7), value: music.isPlaying)
                Button(action: music.nextTrack) {
                    Image(systemName: "forward.fill")
                        .font(.system(size: 12))
                        .foregroundColor(.white.opacity(0.8))
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var clockHero: some View {
        VStack(spacing: 2) {
            Text(Self.timeFormatter.string(from: service.now))
                .font(.system(size: 26, weight: .medium, design: .rounded))
                .foregroundColor(.white)
            Text(Self.dateFormatter.string(from: service.now))
                .font(.system(size: 11))
                .foregroundColor(.white.opacity(0.55))
        }
    }

    /// Live metric chips — the Sapphire widget-card primitive.
    private var chipRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(Array(enabledSlots.enumerated()), id: \.offset) { _, slot in
                    chip(slot)
                }
            }
            .padding(.horizontal, 2)
        }
    }

    @ViewBuilder
    private func chip(_ slot: IslandSlot) -> some View {
        HStack(spacing: 5) {
            chipIcon(slot)
            chipValue(slot)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.white.opacity(0.08))
        )
    }

    /// 翼条/胶囊图标统一入口：单色白系（Sapphire 视觉纪律——正常态
    /// 一律白、异常才给语义色），9.5pt medium。
    private func wingIcon(_ name: String, tint: Color = .white.opacity(0.75)) -> some View {
        Image(systemName: name)
            .font(.system(size: 9.5, weight: .medium))
            .foregroundColor(tint)
    }

    @ViewBuilder
    private func chipIcon(_ slot: IslandSlot) -> some View {
        switch slot {
        case .nextEvent:
            wingIcon("calendar")
        case .timer:
            wingIcon("timer")
        case .focus:
            wingIcon("scope")
        case .gemini:
            wingIcon(gemini.voiceMode ? "waveform" : "sparkles")
        case .sports:
            wingIcon("sportscourt.fill")
        case .finance:
            wingIcon("chart.line.uptrend.xyaxis")
        case .volume:
            wingIcon(volumeIcon, tint: service.volumeMuted ? .orange : .white.opacity(0.75))
        case .cpu:
            wingIcon("cpu.fill", tint: cpuColor)
        case .memory:
            wingIcon("memorychip.fill")
        case .battery:
            // 电池胶囊自带图形+数值，不在 icon 槽里重复渲染。
            EmptyView()
        case .network:
            wingIcon("arrow.down", tint: .white.opacity(0.6))
        }
    }

    @ViewBuilder
    private func chipValue(_ slot: IslandSlot) -> some View {
        switch slot {
        case .nextEvent:
            if let reading = calendar.nextEvent {
                Text("\(Self.eventTimeFormatter.string(from: reading.start)) \(reading.title)")
                    .chipText()
            }
        case .timer:
            Text(timer.caption)
                .chipText()
        case .focus:
            Text("\(L("island.focus", "Focus")) \(focus.caption)")
                .chipText()
        case .gemini:
            Text(replySnippet)
                .chipText()
        case .sports:
            Text(sports.chipMatch?.chipText ?? L("island.sports", "赛事实况"))
                .chipText()
        case .finance:
            Text(finance.quotes.first?.chipText ?? L("island.finance", "行情"))
                .chipText()
        case .volume:
            Text("\(Int(service.volumePercent))%")
                .chipText()
        case .cpu:
            Text("\(Int(service.cpuPercent))%")
                .chipText()
        case .memory:
            Text("\(Int(service.memoryPercent))%")
                .chipText()
        case .battery:
            // 自绘电池胶囊：值相等时跳过重建（翼条每秒刷新链上的
            // 布局循环崩溃源，见 IslandBatteryView 注释）。
            IslandBatteryView(level: Int(service.batteryPercent),
                              charging: service.batteryCharging)
                .equatable()
        case .network:
            // 只显示下行。翼条每秒刷新，任何会让 chip 的 ideal 宽大幅
            // 高频变化的写法（上下行分段/条件拼接）都会触发 AppKit
            // "more Update Constraints passes than views" 约束循环崩溃
            // —— 二分实测：单 Text 恒定形态稳定，其余全部必崩。
            Text(String(format: "%.0fKB/s", service.networkDownKBps))
                .chipText()
        }
    }

    // MARK: - Helpers

    private var cpuColor: Color {
        // 正常态白（融入翼条），过载才亮语义色。
        switch service.cpuPercent {
        case ..<80: return .white.opacity(0.75)
        case ..<90: return .orange
        default: return .red
        }
    }

    /// Speaker icon tracks the live master-volume level (waves grow with it).
    private var volumeIcon: String {
        if service.volumeMuted || service.volumePercent < 1 { return "speaker.slash.fill" }
        switch service.volumePercent {
        case ..<34: return "speaker.wave.1.fill"
        case ..<67: return "speaker.wave.2.fill"
        default: return "speaker.wave.3.fill"
        }
    }

    // Cached formatters — the face re-renders every second via service.now.
    private static let timeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        return f
    }()

    private static let dateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.setLocalizedDateFormatFromTemplate("MdEEE") // e.g. 12/22 周一
        return f
    }()

    // Next-event start time in the chip (HH:mm; the all-day marker "•"
    // comes from CalendarService.timeCaption).
    private static let eventTimeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        return f
    }()

    // 赛事实况 section：未开赛时间（HH:mm）
    private static let matchTimeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        return f
    }()
}

/// 行情 sparkline：近一日走势 CGPath 自绘（红涨绿跌着色由外部传入）。
/// 数据不足 2 点不画（SparklineBuilder 返回 nil 时视图为空）。
struct FinanceSparklineView: View {
    let values: [Double]
    let up: Bool

    var body: some View {
        GeometryReader { geo in
            if let path = SparklineBuilder.path(for: values,
                                                in: geo.size,
                                                inset: 1) {
                Path(path)
                    .stroke(lineColor, lineWidth: 1.2)
            }
        }
    }

    private var lineColor: Color {
        up ? Color.red : Color.green // 中国习惯：红涨绿跌
    }
}

extension Text {
    /// Shared chip typography: SF Pro（default design）+ 等宽数字，
    /// 数值白 0.92 —— 不再用 monospaced design（与翼条时间字体打架）。
    func chipText() -> Text {
        self.font(.system(size: 11, weight: .medium))
            .monospacedDigit()
            .foregroundColor(.white.opacity(0.92))
    }
}

/// Sapphire 风电池胶囊：自绘外框 + 电量填充 + 顶部凸起，充电亮绿、
/// 低电转红。百分比数字挂在胶囊右侧，替代原来「闪电 emoji + %」的拼凑感。
/// 刘海翼条的自绘电池胶囊。
/// Equatable + .equatable() 调用是硬性要求：翼条 body 每秒随
/// batteryPercent 重算，若不加值相等短路，胶囊的多层 ZStack 会每次
/// 重进 hosting 布局，触发 AppKit "more Update Constraints passes
/// than views" 约束循环崩溃（实测）；equatable 挡掉 99% 的无谓重建。
/// 布局纪律：子视图不溢出父 bounds（正极凸起用 HStack 并排，不用
/// offset 挤出外框）。
struct IslandBatteryView: View, Equatable {
    let level: Int       // 0-100（-1 视为未知，渲染空壳）
    let charging: Bool

    static func == (lhs: IslandBatteryView, rhs: IslandBatteryView) -> Bool {
        lhs.level == rhs.level && lhs.charging == rhs.charging
    }

    private var ratio: Double {
        guard level > 0 else { return 0 }
        return min(1, Double(level) / 100)
    }

    private var fillColor: Color {
        if charging { return .green }
        switch level {
        case ..<20: return .red
        case ..<40: return .orange
        default: return .white.opacity(0.85)
        }
    }

    var body: some View {
        HStack(spacing: 5) {
            capsule
            Text("\(max(0, level))%")
                .font(.system(size: 11, weight: .medium))
                .monospacedDigit()
                .foregroundColor(.white.opacity(0.92))
        }
        .lineLimit(1)
        .fixedSize()
    }

    private var capsule: some View {
        HStack(spacing: 0.8) {
            // 外框 + 填充 + 充电闪电，全部收在一个不溢出的圆角胶囊里
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 3.5, style: .continuous)
                    .fill(Color.black.opacity(0.55))
                    .frame(width: 23, height: 11.5)
                RoundedRectangle(cornerRadius: 3.5, style: .continuous)
                    .stroke(Color.white.opacity(0.5), lineWidth: 1)
                    .frame(width: 23, height: 11.5)

                if level >= 0 {
                    // 电量填充（留 1.5pt 内边距）
                    RoundedRectangle(cornerRadius: 2.2, style: .continuous)
                        .fill(fillColor)
                        .frame(width: max(2.5, 20 * ratio), height: 7.5)
                        .padding(.leading, 1.5)

                    if charging {
                        Image(systemName: "bolt.fill")
                            .font(.system(size: 6.5, weight: .bold))
                            // 填充够宽时黑闪电压在绿条上；窄条时改白，落在黑底仍可见。
                            .foregroundColor(level >= 20 ? .black : .white)
                            .frame(width: 23, height: 11.5)
                    }
                }
            }
            // 右侧正极凸起：并排布局，不 offset 溢出父 bounds
            RoundedRectangle(cornerRadius: 1, style: .continuous)
                .fill(Color.white.opacity(0.5))
                .frame(width: 1.8, height: 4.5)
        }
        .frame(width: 26.5, height: 12)
    }
}
