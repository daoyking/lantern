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
    /// When hosted in the real notch stage, the stage owns the background,
    /// shape, tap gesture and hover morph — the face renders content only.
    var notchMode: Bool = false
    // Owns the music controller reactively — without observing it, the
    // face would only refresh track changes on the 1s metric tick.
    @ObservedObject var music: MusicControllerService
    // Calendar next-event slot: observed so a fresh reading repaints it.
    @ObservedObject var calendar: CalendarService
    // Quick timer: observed so the countdown repaints on the 1s metric tick.
    @ObservedObject var timer: QuickTimerService
    @ObservedObject var gemini: GeminiLiveService
    @ObservedObject var focus: FocusService
    @AppStorage(DefaultsKey.islandShowTime.rawValue) private var showTime = true
    @AppStorage(DefaultsKey.islandShowDate.rawValue) private var showDate = false
    @AppStorage(DefaultsKey.islandShowWeather.rawValue) private var showWeather = false
    @AppStorage(DefaultsKey.islandShowMusic.rawValue) private var showMusic = false
    @AppStorage(DefaultsKey.islandShowNextEvent.rawValue) private var showNextEvent = false
    @AppStorage(DefaultsKey.islandShowGemini.rawValue) private var showGemini = false
    // Timer slot follows the quickTimer feature toggle, not a dedicated key.
    @AppStorage(DefaultsKey.featureEnabledKey("quickTimer")) private var showTimer = false
    // Focus slot likewise follows the focusMode feature toggle.
    @AppStorage(DefaultsKey.featureEnabledKey("focusMode")) private var showFocus = false
    @AppStorage(DefaultsKey.islandShowVolume.rawValue) private var showVolume = false
    @AppStorage(DefaultsKey.islandShowCPU.rawValue) private var showCPU = true
    @AppStorage(DefaultsKey.islandShowMemory.rawValue) private var showMemory = true
    @AppStorage(DefaultsKey.islandShowBattery.rawValue) private var showBattery = true
    @AppStorage(DefaultsKey.islandShowNetwork.rawValue) private var showNetwork = true

    private enum IslandSlot { case nextEvent, timer, focus, gemini, volume, cpu, memory, battery, network }

    init(service: DynamicIslandService, notchMode: Bool = false) {
        self.service = service
        self.notchMode = notchMode
        // AppDelegate creates the controller at registration time; tests
        // may run without it, so fall back to a throwaway instance.
        _music = ObservedObject(wrappedValue: MusicControllerService.shared
            ?? MusicControllerService(feature: .musicPlayPause))
        _calendar = ObservedObject(wrappedValue: CalendarService.shared)
        _timer = ObservedObject(wrappedValue: QuickTimerService.shared)
        _focus = ObservedObject(wrappedValue: FocusService.shared)
        _gemini = ObservedObject(wrappedValue: GeminiLiveService.shared)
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
        if showVolume, service.volumePercent >= 0 { slots.append(.volume) }
        if showCPU { slots.append(.cpu) }
        if showMemory { slots.append(.memory) }
        if showBattery, service.batteryPercent >= 0 { slots.append(.battery) }
        if showNetwork { slots.append(.network) }
        return slots
    }

    var body: some View {
        if notchMode {
            // The real notch stage draws the silhouette, handles hover/click
            // morph and shape. The face contributes content only. A closed
            // notch is a plain black slab, so content lives in the expanded
            // state alone (Sapphire's behaviour).
            notchBody
        } else {
            legacyBody
        }
    }

    /// Content-only body hosted inside the real notch stage.
    @ViewBuilder
    private var notchBody: some View {
        if service.expanded {
            notchExpandedContent
        }
    }

    /// Sapphire-style expanded stage: a top strip of notch-bar icons plus a
    /// horizontal row of widget panes (music / weather / calendar / focus),
    /// separated only by whitespace — Sapphire draws no divider lines.
    private var notchExpandedContent: some View {
        VStack(alignment: .leading, spacing: 0) {
            notchBar
                .padding(.horizontal, 16)
                .padding(.top, 2)
                .padding(.bottom, 8)
            widgetStage
                .padding(.horizontal, 16)
                .padding(.bottom, 12)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// The thin icon strip pinned just under the hardware notch, mirroring
    /// Sapphire's gear / shelf / focus … battery / volume row.
    private var notchBar: some View {
        HStack(spacing: 14) {
            Image(systemName: "gearshape").widgetBarIcon()
            Image(systemName: "folder").widgetBarIcon()
            if showFocus { Image(systemName: "sparkles").widgetBarIcon() }
            Spacer()
            if showBattery, service.batteryPercent >= 0 {
                HStack(spacing: 3) {
                    Image(systemName: "battery.100").widgetBarIcon()
                    Text("\(Int(service.batteryPercent))").widgetBarLabel()
                }
            }
            if showVolume, service.volumePercent >= 0 {
                Image(systemName: volumeIcon).widgetBarIcon()
            }
        }
        .foregroundColor(.white.opacity(0.45))
    }

    /// Four widget panes in a row, each flexing to fill equal width. Only
    /// panes with live data / enabled toggles appear; never fabricate data.
    private var widgetStage: some View {
        HStack(alignment: .top, spacing: 22) {
            musicWidget
            clockWeatherWidget
            calendarWidget
            metricsWidget
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
    }

    /// The original free-floating island body (kept as a fallback path).
    private var legacyBody: some View {
        ZStack(alignment: .top) {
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
            Button(L("island.openPanel", "Open Lantern Panel")) {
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
            // Left wing: the clock, alone.
            HStack(spacing: 0) {
                if showTime {
                    Text(Self.timeFormatter.string(from: service.now))
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .foregroundColor(.white)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, 14)
            .contentShape(Rectangle())
            .onTapGesture { service.toggleExpanded() }

            // The real notch occupies the middle of the slab.
            Color.clear.frame(width: 184)

            // Right wing: date and weather.
            HStack(spacing: 7) {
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

    // MARK: - Expanded: hero + chip row (Sapphire notch-hub layout)

    private var expandedContent: some View {
        VStack(spacing: 10) {
            hero
            chipRow
        }
        // The hardware notch hides the top band at the screen's horizontal
        // centre — park the content just below it.
        .padding(.top, DynamicIslandService.notchHeight + 4)
        .padding(.bottom, 10)
        .padding(.horizontal, 14)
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
        VStack(spacing: 3) {
            Text(Self.timeFormatter.string(from: service.now))
                .font(.system(size: 34, weight: .light, design: .rounded))
                .foregroundColor(.white)
                .monospacedDigit()
            Text(Self.dateFormatter.string(from: service.now))
                .font(.system(size: 11, weight: .medium))
                .foregroundColor(.white.opacity(0.45))
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 2)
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
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(Color.white.opacity(0.07))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .stroke(Color.white.opacity(0.06), lineWidth: 0.5)
        )
        .fixedSize(horizontal: true, vertical: false)
    }

    /// Symbol name per slot. Colour is deliberately uniform (soft white) —
    /// a row of rainbow icons inside a 340pt card reads as noise, not data.
    /// Only CPU keeps a state colour because load level is the one signal
    /// where hue carries meaning at a glance.
    private func chipIcon(_ slot: IslandSlot) -> some View {
        let symbol: String = {
            switch slot {
            case .nextEvent: return "calendar"
            case .timer:     return "timer"
            case .focus:     return "scope"
            case .gemini:    return gemini.voiceMode ? "waveform" : "sparkles"
            case .volume:    return volumeIcon
            case .cpu:       return "cpu.fill"
            case .memory:    return "memorychip.fill"
            case .battery:   return "bolt.fill"
            case .network:   return "arrow.down"
            }
        }()
        return Image(systemName: symbol)
            .font(.system(size: 11, weight: .medium))
            .foregroundColor(slot == .cpu ? cpuColor : .white.opacity(0.55))
    }

    @ViewBuilder
    private func chipValue(_ slot: IslandSlot) -> some View {
        switch slot {
        case .nextEvent:
            if let reading = calendar.nextEvent {
                HStack(spacing: 5) {
                    Text(Self.eventTimeFormatter.string(from: reading.start))
                        .font(.system(size: 10, weight: .semibold, design: .monospaced))
                        .foregroundColor(.white.opacity(0.5))
                    Text(reading.title)
                        .chipText()
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
                .frame(maxWidth: 130, alignment: .leading)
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
                .lineLimit(1)
                .truncationMode(.tail)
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

    private static let monthFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "MMM"
        return f
    }()

    private static let weekdayFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "EEE"
        return f
    }()

    private static let dayFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "d"
        return f
    }()

    // MARK: - Sapphire widget panes (real data only)

    /// Music pane: album-art square, title/artist, transport controls. The
    /// art is a symbol tile when no artwork is exposed by the controller —
    /// never a fabricated cover image.
    private var musicWidget: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Group {
                    if let art = music.artwork {
                        Image(nsImage: art)
                            .resizable()
                            .scaledToFill()
                    } else {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(LinearGradient(colors: [.purple.opacity(0.55), .blue.opacity(0.35)],
                                                 startPoint: .topLeading, endPoint: .bottomTrailing))
                            .overlay(Image(systemName: "music.note").font(.system(size: 18)).foregroundColor(.white.opacity(0.9)))
                    }
                }
                .frame(width: 44, height: 44)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                VStack(alignment: .leading, spacing: 3) {
                    Text(music.trackTitle ?? L("island.noMusic", "Not Playing"))
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(.white)
                        .lineLimit(1).truncationMode(.tail)
                    Text(music.trackArtist ?? L("island.musicHint", "Open Apple Music"))
                        .font(.system(size: 10))
                        .foregroundColor(.white.opacity(0.45))
                        .lineLimit(1).truncationMode(.tail)
                }
            }
            HStack(spacing: 18) {
                Button { music.previousTrack() } label: {
                    Image(systemName: "backward.fill").font(.system(size: 11))
                }
                Button { music.playPause() } label: {
                    Image(systemName: music.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 13, weight: .semibold))
                }
                Button { music.nextTrack() } label: {
                    Image(systemName: "forward.fill").font(.system(size: 11))
                }
            }
            .buttonStyle(.plain)
            .foregroundColor(.white.opacity(0.8))
            .frame(width: 88)
        }
        .frame(width: 210, alignment: .leading)
    }

    /// Weather pane when the slot is on, otherwise the clock — Sapphire's
    /// second column is always occupied, and a clock is honest idle content.
    private var clockWeatherWidget: some View {
        VStack(alignment: .leading, spacing: 5) {
            if showWeather, let temp = service.weatherTempC {
                // Sapphire weather card: big symbol + temperature on the
                // left, condition + wind + humidity stacked on the right.
                HStack(alignment: .top, spacing: 10) {
                    HStack(alignment: .top, spacing: 4) {
                        if let code = service.weatherCode {
                            Image(systemName: IslandWeatherService.symbol(for: code))
                                .font(.system(size: 30, weight: .light))
                                .foregroundColor(.white.opacity(0.9))
                        }
                        Text("\(Int(temp))°")
                            .font(.system(size: 42, weight: .light, design: .rounded))
                            .foregroundColor(.white)
                            .monospacedDigit()
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        if let code = service.weatherCode {
                            let cond = IslandWeatherService.condition(for: code)
                            Text(L(cond.key, cond.english))
                                .font(.system(size: 11, weight: .medium))
                                .foregroundColor(.white.opacity(0.8))
                                .lineLimit(1)
                        }
                        if let wind = service.weatherWindKmh {
                            HStack(spacing: 3) {
                                Image(systemName: "wind").font(.system(size: 9))
                                Text(String(format: "%.0f km/h", wind)).font(.system(size: 10, design: .monospaced))
                            }
                            .foregroundColor(.white.opacity(0.5))
                        }
                        if let hum = service.weatherHumidity {
                            HStack(spacing: 3) {
                                Image(systemName: "humidity").font(.system(size: 9))
                                Text("\(hum)%").font(.system(size: 10, design: .monospaced))
                            }
                            .foregroundColor(.white.opacity(0.5))
                        }
                    }
                }
            } else {
                Text(Self.timeFormatter.string(from: service.now))
                    .font(.system(size: 40, weight: .light, design: .rounded))
                    .foregroundColor(.white)
                    .monospacedDigit()
                Text(Self.dateFormatter.string(from: service.now))
                    .font(.system(size: 10))
                    .foregroundColor(.white.opacity(0.45))
            }
        }
        .frame(width: 210, alignment: .leading)
    }

    /// Calendar pane, Sapphire-style: big month heading + a real one-week
    /// strip (today highlighted blue) + the next event. Every date comes from
    /// Calendar.current — nothing is invented.
    private var calendarWidget: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(Self.monthFormatter.string(from: service.now))
                .font(.system(size: 22, weight: .semibold, design: .rounded))
                .foregroundColor(.blue)
            HStack(spacing: 9) {
                ForEach(weekDays, id: \.self) { day in
                    VStack(spacing: 2) {
                        Text(Self.weekdayFormatter.string(from: day))
                            .font(.system(size: 8, weight: .medium))
                            .foregroundColor(.white.opacity(0.4))
                        Text(Self.dayFormatter.string(from: day))
                            .font(.system(size: 13, weight: .semibold, design: .rounded))
                            .monospacedDigit()
                            .foregroundColor(Calendar.current.isDateInToday(day) ? .blue : .white.opacity(0.75))
                    }
                    .frame(width: 18)
                }
            }
            if showNextEvent, let event = calendar.nextEvent {
                HStack(spacing: 6) {
                    Text(Self.eventTimeFormatter.string(from: event.start))
                        .font(.system(size: 10, weight: .semibold, design: .monospaced))
                        .foregroundColor(.white.opacity(0.5))
                    Text(event.title)
                        .font(.system(size: 10))
                        .foregroundColor(.white)
                        .lineLimit(1).truncationMode(.tail)
                }
            } else {
                Text(L("island.noEvents", "No events scheduled"))
                    .font(.system(size: 9))
                    .foregroundColor(.white.opacity(0.4))
                    .lineLimit(1)
            }
        }
        .frame(width: 200, alignment: .leading)
    }

    /// The seven days of the current week, computed live so the highlighted
    /// day always matches the real system date.
    private var weekDays: [Date] {
        let cal = Calendar.current
        guard let start = cal.dateInterval(of: .weekOfMonth, for: service.now)?.start else { return [] }
        return (0..<7).compactMap { cal.date(byAdding: .day, value: $0, to: start) }
    }

    /// Metrics pane: Lantern's signature — compact live readings. Sapphire's
    /// fourth slot is a status widget; here it carries the genuine telemetry.
    private var metricsWidget: some View {
        VStack(alignment: .leading, spacing: 7) {
            metricRow(icon: "cpu.fill", label: "CPU", value: "\(Int(service.cpuPercent))%", color: cpuColor)
            metricRow(icon: "memorychip.fill", label: "MEM", value: "\(Int(service.memoryPercent))%", color: .white.opacity(0.5))
            metricRow(icon: "arrow.down", label: "NET", value: String(format: "%.0fK", service.networkDownKBps), color: .white.opacity(0.5))
            if showBattery, service.batteryPercent >= 0 {
                metricRow(icon: "bolt.fill", label: "BAT", value: "\(Int(service.batteryPercent))%", color: .white.opacity(0.5))
            }
        }
        .frame(width: 170, alignment: .leading)
    }

    private func metricRow(icon: String, label: String, value: String, color: Color) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon).font(.system(size: 10)).foregroundColor(color).frame(width: 14)
            Text(label).font(.system(size: 9, weight: .medium)).foregroundColor(.white.opacity(0.35)).frame(width: 28, alignment: .leading)
            Text(value).font(.system(size: 11, weight: .medium, design: .monospaced)).foregroundColor(.white).monospacedDigit()
        }
    }
}

extension View {
    /// Icon in Sapphire's thin notch-bar strip under the hardware notch.
    func widgetBarIcon() -> some View {
        self.font(.system(size: 11, weight: .medium))
    }
}

extension Text {
    /// Small numeric label beside a notch-bar icon (e.g. battery percent).
    func widgetBarLabel() -> some View {
        self.font(.system(size: 9, weight: .medium, design: .monospaced))
    }

    /// Shared chip typography: compact digits for live values. Returns Text
    /// so callers can chain Text-only modifiers; single-line truncation is
    /// applied at each call site before it widens the chip.
    func chipText() -> Text {
        self.font(.system(size: 11, weight: .medium, design: .monospaced))
            .foregroundColor(.white)
    }
}
