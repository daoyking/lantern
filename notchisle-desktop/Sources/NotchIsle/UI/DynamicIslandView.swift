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
                RoundedRectangle(cornerRadius: service.expanded ? 20 : 0, style: .continuous)
                    .fill(Color.black.opacity(service.expanded ? 0.45 : 0.92))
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
                expandedContent
            } else {
                idleWing
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { service.toggleExpanded() }
        .contextMenu {
            Button(L("island.openPanel", "Open NotchIsle Panel")) {
                NotificationCenter.default.post(name: .lanternTogglePanel, object: nil)
            }
        }
        .animation(.spring(response: 0.35, dampingFraction: 0.8), value: service.expanded)
    }

    // MARK: - Idle: clock wings (time on the left, date + weather on the right)

    /// The idle slab flanks the hardware notch with one wing each side:
    /// time lives alone on the left, date + weather on the right — visually
    /// balanced around the notch instead of crowding one corner.
    private var idleWing: some View {
        HStack(spacing: 0) {
            // 左翼：时间 + CPU/内存（Sapphire 刘海栏左组）
            HStack(spacing: 9) {
                if showTime {
                    Text(Self.timeFormatter.string(from: service.now))
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .foregroundColor(.white)
                }
                if enabledSlots.contains(.cpu) { barChip(.cpu) }
                if enabledSlots.contains(.memory) { barChip(.memory) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, 14)
            .contentShape(Rectangle())
            .onTapGesture { service.toggleExpanded() }

            // The real notch occupies the middle of the slab.
            Color.clear.frame(width: 184)

            // 右翼：电量 / 网速 / 天气 / 日期（Sapphire 刘海栏右组）
            HStack(spacing: 9) {
                if enabledSlots.contains(.battery) { barChip(.battery) }
                if enabledSlots.contains(.network) { barChip(.network) }
                if showDate {
                    Text(Self.dateFormatter.string(from: service.now))
                        .font(.system(size: 10))
                        .foregroundColor(.white.opacity(0.55))
                        .lineLimit(1)
                }
                if showWeather, let temp = service.weatherTempC {
                    HStack(spacing: 2) {
                        if let code = service.weatherCode {
                            Image(systemName: IslandWeatherService.symbol(for: code))
                                .font(.system(size: 9))
                                .foregroundColor(.cyan)
                        }
                        Text("\(Int(temp))°")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundColor(.white.opacity(0.85))
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
            .padding(.trailing, 14)
            .contentShape(Rectangle())
            .onTapGesture { service.toggleExpanded() }
        }
        .animation(.snappy(duration: 0.3), value: service.weatherTempC)
    }

    /// 刘海栏里的小指标：图标 + 数值，10pt，紧贴时间/日期。
    private func barChip(_ slot: IslandSlot) -> some View {
        HStack(spacing: 3) {
            chipIcon(slot)
            chipValue(slot)
        }
        .lineLimit(1)
        .fixedSize()
    }

    // MARK: - Expanded: 横向舞台（音乐 / 天气 / 日历 / 专注）

    /// Sapphire 展开态是横向舞台：四块小组件并排铺满，而不是竖排 hero。
    private var stageStrip: some View {
        // 块宽按 Sapphire 实测栅格固定：音乐 287 / 天气 175 / 日历 229 /
        // 专注 225，块间 1pt 分隔线 + 14pt 留白，整体左缩进 128。
        HStack(alignment: .top, spacing: 0) {
            stageMusic.frame(width: 287, alignment: .leading)
            stageDivider
            stageWeather.frame(width: 175, alignment: .leading)
            stageDivider
            stageCalendar.frame(width: 229, alignment: .leading)
            stageDivider
            stageFocus.frame(width: 225, alignment: .leading)
            Spacer(minLength: 0)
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

    // MARK: 音乐

    @ViewBuilder
    private var stageMusic: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 9) {
                ZStack {
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(LinearGradient(colors: [Color(red: 0.36, green: 0.62, blue: 1.0),
                                                      Color(red: 0.75, green: 0.48, blue: 1.0)],
                                             startPoint: .topLeading, endPoint: .bottomTrailing))
                    Image(systemName: "music.note")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(.white)
                }
                .frame(width: 38, height: 38)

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
            Spacer(minLength: 0)
        }
    }

    // MARK: 日历

    @ViewBuilder
    private var stageCalendar: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(Self.monthFormatter.string(from: service.now))
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(.white.opacity(0.85))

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
            if focus.endAt != nil {
                focusRing(
                    progress: Double(focus.remainingSeconds) / Double(FocusService.sessionSeconds),
                    time: Self.countdown(seconds: focus.remainingSeconds),
                    title: L("island.stage.focusing", "专注进行中"),
                    subtitle: L("island.stage.focusLeft", "25 分钟一轮 · 剩 \(max(1, focus.remainingSeconds / 60)) 分"),
                    tint: .purple
                )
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
                )
                .contentShape(Rectangle())
                .onTapGesture { focus.setRunning(true) }
            }
            Spacer(minLength: 0)
        }
    }

    /// 专注/计时进度环：46pt 圆环 + 中心倒计时，右侧标题与说明。
    private func focusRing(progress: Double,
                           time: String,
                           title: String,
                           subtitle: String,
                           tint: Color) -> some View {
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

    @ViewBuilder
    private func chipIcon(_ slot: IslandSlot) -> some View {
        switch slot {
        case .nextEvent:
            Image(systemName: "calendar")
                .font(.system(size: 10))
                .foregroundColor(.blue)
        case .timer:
            Image(systemName: "timer")
                .font(.system(size: 10))
                .foregroundColor(.orange)
        case .focus:
            Image(systemName: "scope")
                .font(.system(size: 10))
                .foregroundColor(.purple)
        case .gemini:
            Image(systemName: gemini.voiceMode ? "waveform" : "sparkles")
                .font(.system(size: 10))
                .foregroundColor(.cyan)
        case .sports:
            Image(systemName: "sportscourt.fill")
                .font(.system(size: 10))
                .foregroundColor(.green)
        case .finance:
            Image(systemName: "chart.line.uptrend.xyaxis")
                .font(.system(size: 10))
                .foregroundColor(.yellow)
        case .volume:
            Image(systemName: volumeIcon)
                .font(.system(size: 10))
                .foregroundColor(service.volumeMuted ? .orange : .white.opacity(0.85))
        case .cpu:
            Image(systemName: "cpu.fill")
                .font(.system(size: 10))
                .foregroundColor(cpuColor)
        case .memory:
            Image(systemName: "memorychip.fill")
                .font(.system(size: 10))
                .foregroundColor(.purple)
        case .battery:
            Image(systemName: "bolt.fill")
                .font(.system(size: 10))
                .foregroundColor(.green)
        case .network:
            Image(systemName: "arrow.down")
                .font(.system(size: 10))
                .foregroundColor(.teal)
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
            Text("\(Int(service.batteryPercent))%")
                .chipText()
        case .network:
            Text(String(format: "%.0fKB/s", service.networkDownKBps))
                .chipText()
        }
    }

    // MARK: - Helpers

    private var cpuColor: Color {
        switch service.cpuPercent {
        case ..<50: return .green
        case ..<80: return .orange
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
    /// Shared chip typography: compact, monospaced digits for live values.
    func chipText() -> Text {
        self.font(.system(size: 11, weight: .medium, design: .monospaced))
            .foregroundColor(.white)
    }
}
