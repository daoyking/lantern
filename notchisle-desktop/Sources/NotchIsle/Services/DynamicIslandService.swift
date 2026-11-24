// DynamicIslandService.swift — floating island window with live metrics
//
// macOS has no native Dynamic Island API, so this builds the island honestly:
// a real borderless, non-activating panel pinned to the top-centre of the
// main screen (over the notch region on notched Macs), rendering genuine
// CPU / memory / battery telemetry from SystemMetrics. No fabricated data,
// no dead preview scaffolding. Disable the feature and the window closes;
// the system underneath is never modified.

import AppKit
import Combine
import Foundation
import SwiftUI

public final class DynamicIslandService: BaseFeatureService {

    /// Instance registered with FeatureRuntime — the island window's owner.
    public private(set) static var shared: DynamicIslandService?

    // MARK: - Geometry

    /// Height of the hardware-notch zone (safeAreaInsets.top on notched
    /// Macs). The physical notch hides anything drawn in this band at the
    /// screen's horizontal centre, so expanded content must stay below it.
    static var notchHeight: CGFloat {
        let h = NSScreen.main?.safeAreaInsets.top ?? 0
        return h >= 24 ? h : 32
    }

    /// Idle state carries the clock wing: time / date / weather live on the
    /// idle slab (user request: they leave the expanded hub entirely). The
    /// slab is wide enough for the hardware notch (184pt) plus a right wing
    /// (~150pt) that hosts the row, centred like the notch itself. Constant
    /// width keeps the idle look stable whether or not weather is available.
    private static var compactSize: CGSize {
        CGSize(width: 520, height: notchHeight)
    }
    private static let topInset: CGFloat = 0   // flush with the top edge

    /// Expanded hub: Sapphire 的横向舞台（音乐 / 天气 / 日历 / 专注 四块并排），
    /// 下方是指标 chip 行与可选的体育 / 财经面板。
    static let expandedWidth: CGFloat = 1230
    static let stageHeight: CGFloat = 92

    private var expandedSize: CGSize {
        var height = Self.notchHeight + Self.stageHeight + 24
        if sportsSectionVisible { height += 104 }
        if financeSectionVisible { height += 96 }
        return CGSize(width: Self.expandedWidth, height: height)
    }

    /// Sports section shows while its slot is on AND the scoreboard has
    /// matches; an empty/failed feed collapses to zero height.
    private var sportsSectionVisible: Bool {
        Self.slotEnabled(.islandShowSports, defaultIfUnset: false)
            && !SportsLiveService.shared.panelMatches.isEmpty
    }

    /// Finance section shows while its slot is on AND quotes are loaded.
    private var financeSectionVisible: Bool {
        Self.slotEnabled(.islandShowFinance, defaultIfUnset: false)
            && !FinanceWidgetService.shared.quotes.isEmpty
    }

    /// Slot flags default ON for the metrics the island always showed
    /// (cpu/memory/battery/network) and the clock; volume/date start OFF.
    static func slotEnabled(_ key: DefaultsKey, defaultIfUnset: Bool) -> Bool {
        let defaults = UserDefaults.standard
        return defaults.object(forKey: key.rawValue) == nil
            ? defaultIfUnset
            : defaults.bool(forKey: key.rawValue)
    }

    // MARK: - Live state (observed by the island face)

    @Published public private(set) var cpuPercent: Double = 0
    @Published public private(set) var memoryPercent: Double = 0
    /// -1 means no battery (desktops); the face hides the gauge then.
    @Published public private(set) var batteryPercent: Double = -1
    @Published public private(set) var networkDownKBps: Double = 0
    /// -1 means the output device exposes no master volume; face hides it.
    @Published public private(set) var volumePercent: Double = -1
    @Published public private(set) var volumeMuted: Bool = false
    /// Nil means no weather reading yet (slot off, or location denied) —
    /// the face hides the slot then.
    @Published public private(set) var weatherTempC: Double?
    @Published public private(set) var weatherCode: Int?

    /// Next-event slot presence — mirrors CalendarService so the expanded
    /// panel reserves width for the cell only when a reading actually exists.
    @Published public private(set) var calendarHasEvent: Bool = false
    /// Refreshed every tick so clock/date slots re-render.
    @Published public private(set) var now: Date = Date()

    @Published public private(set) var expanded: Bool = false

    // MARK: - Window plumbing

    private var panel: NSPanel?
    private var timer: Timer?
    private let metrics = SystemMetrics()
    /// Weather polling runs only while the island does, and only when the
    /// slot is on (lazy: no CLLocationManager touch until the island starts).
    private lazy var weather = IslandWeatherService()

    override public init(feature: AppFeature) {
        super.init(feature: feature)
        Self.shared = self
    }

    // MARK: - Lifecycle

    override public func start() throws {
        createPanelIfNeeded()
        panel?.orderFrontRegardless()   // non-activating: never steals focus
        startTimer()
    }

    override public func stop() throws {
        timer?.invalidate()
        timer = nil
        weather.setRunning(false)
        CalendarService.shared.setRunning(false)
        panel?.orderOut(nil)
    }

    deinit {
        timer?.invalidate()
    }

    // MARK: - Public API (wired from the island face)

    public func toggleExpanded() {
        // AppKit 不允许“内容换树”和“窗口改尺寸”发生在同一个 layout pass：
        // NSHostingView 会在 windowDidLayout 里反过来 setFrame，与手动
        // setFrame 互相触发，最后以 “more Update Constraints passes than
        // views” 抛异常退出。因此分两步：先改窗口尺寸（内容还是旧的、
        // 便宜的树），下一拍再换内容；收起时顺序相反。
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            if self.expanded {
                withAnimation(.snappy(duration: 0.22)) { self.expanded = false }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.06) { [weak self] in
                    self?.applyPanelFrame(expanded: false)
                }
            } else {
                IslandWeatherService.shared?.requestAuthorizationOnUserGesture()
                self.applyPanelFrame(expanded: true)
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.06) { [weak self] in
                    guard let self else { return }
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                        self.expanded = true
                    }
                }
            }
        }
    }

    /// Grow/shrink the panel around its centre-x with the top edge pinned,
    /// so the visual pill morphs in place instead of drifting.
    private func resizePanel() { applyPanelFrame(expanded: expanded) }

    private func applyPanelFrame(expanded target: Bool) {
        guard let panel, let screen = NSScreen.main else { return }
        let size = target ? expandedSize : Self.compactSize
        let frame = NSRect(
            x: screen.frame.midX - size.width / 2,
            y: screen.frame.maxY - size.height - Self.topInset,
            width: size.width,
            height: size.height
        )
        // Instant frame move, no animator(): forcing a display inside the
        // click's display cycle is what trips the constraint reentrancy. The
        // content still springs — the withAnimation above drives it.
        panel.setFrame(frame, display: false)
    }

    // MARK: - Panel

    private func createPanelIfNeeded() {
        guard panel == nil, let screen = NSScreen.main else { return }

        let size = expanded ? expandedSize : Self.compactSize
        let origin = CGPoint(
            x: screen.frame.midX - Self.compactSize.width / 2,
            y: screen.frame.maxY - size.height - Self.topInset
        )
        let p = NSPanel(
            contentRect: NSRect(origin: origin, size: size),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = false
        p.isMovable = false
        p.hidesOnDeactivate = false
        p.level = .statusBar
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        let hosting = NSHostingView(
            rootView: DynamicIslandFace(service: self)
                .environment(\.colorScheme, .dark)
        )
        // 关键：不要让 SwiftUI 按内容自动改窗口尺寸。展开/收起完全由
        // resizePanel() 控制；否则 NSHostingView 会在 windowDidLayout 里
        // 反过来 setFrame，与我们手动改 frame 互相打架，触发
        // “more Update Constraints passes than views” 的 AppKit 异常。
        hosting.sizingOptions = []
        p.contentView = hosting
        panel = p
    }

    // MARK: - Telemetry (all values genuine)

    private func startTimer() {
        guard timer == nil else { return }
        refresh()
        timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            self?.refresh()
        }
    }

    private func refresh() {
        let s = metrics.snapshot()
        cpuPercent = s.cpuUsage
        memoryPercent = s.memoryPressure
        networkDownKBps = s.networkDownKBps
        if s.batteryPercent >= 0 {
            batteryPercent = s.batteryPercent
        }
        volumePercent = s.volumePercent
        volumeMuted = s.volumeMuted
        // Weather slot: start/stop the poller to match the toggle, then
        // mirror its readings into published state for the face.
        let wantWeather = Self.slotEnabled(.islandShowWeather, defaultIfUnset: false)
        weather.setRunning(wantWeather)
        weatherTempC = wantWeather ? weather.temperatureC : nil
        weatherCode = wantWeather ? weather.weatherCode : nil
        // Music slot: same slot-driven pattern — poll AppleScript only
        // while the slot is on; the controller lives in FeatureRuntime
        // (created by AppDelegate) so panel actions share one instance.
        let wantMusic = Self.slotEnabled(.islandShowMusic, defaultIfUnset: false)
        if wantMusic {
            MusicControllerService.shared?.setRunning(true)
        } else {
            MusicControllerService.shared?.setRunning(false)
        }
        // Next-event slot: run the calendar poller while the slot is on;
        // mirror whether a reading exists so the panel width matches.
        let wantCalendar = Self.slotEnabled(.islandShowNextEvent, defaultIfUnset: false)
        if wantCalendar {
            CalendarService.shared.setRunning(true)
            CalendarService.shared.refresh()
        } else {
            CalendarService.shared.setRunning(false)
        }
        calendarHasEvent = wantCalendar && CalendarService.shared.nextEvent != nil
        // Sports/finance slots: drive their pollers exactly like the other
        // slot-run services (setRunning is idempotent).
        SportsLiveService.shared.setRunning(Self.slotEnabled(.islandShowSports, defaultIfUnset: false))
        FinanceWidgetService.shared.setRunning(Self.slotEnabled(.islandShowFinance, defaultIfUnset: false))
        // The sports/finance sections change the expanded height as data
        // arrives — re-fit the panel when the target height drifts.
        if expanded {
            let targetHeight = Int(expandedSize.height)
            if targetHeight != lastExpandedHeight {
                lastExpandedHeight = targetHeight
                resizePanel()
            }
        }
        now = Date()
    }

    /// Last expanded height we resized to (drift detector, see refresh()).
    private var lastExpandedHeight: Int = 0
}
