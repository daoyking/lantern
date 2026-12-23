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

/// 刘海面板展开/收起的动画方式（设置页「外观」可选）。
/// rawValue 直接持久化到 DefaultsKey.islandTransitionStyle。
public enum IslandTransitionStyle: Int, CaseIterable {
    case fade = 0
    case slide = 1
    case bounce = 2

    public var label: String {
        switch self {
        case .fade:   return "淡入"
        case .slide:  return "滑动"
        case .bounce: return "弹跳"
        }
    }

    /// 展开动画。淡入用透明度、滑动用 snappy、弹跳用低阻尼 spring。
    public var open: Animation {
        switch self {
        case .fade:   return .easeInOut(duration: 0.28)
        case .slide:  return .spring(response: 0.35, dampingFraction: 0.8)
        case .bounce: return .spring(response: 0.45, dampingFraction: 0.55)
        }
    }

    /// 收起动画：比展开略快，避免关面板时拖沓。
    public var close: Animation {
        switch self {
        case .fade:   return .easeInOut(duration: 0.20)
        case .slide:  return .snappy(duration: 0.22)
        case .bounce: return .spring(response: 0.30, dampingFraction: 0.6)
        }
    }

    public static func fromDefaults() -> IslandTransitionStyle {
        let raw = UserDefaults.standard.integer(forKey: DefaultsKey.islandTransitionStyle.rawValue)
        return IslandTransitionStyle(rawValue: raw) ?? .slide
    }
}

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

    /// True only when a physical notch exists (safe-area top >= 24pt).
    /// The idle slab reserves its 184pt centre gap for the hardware notch
    /// only in this case; on flat / external displays that gap is dead space.
    /// 纯函数形式：一台机器只有一种屏幕，无法同时渲染两种刘海形态；
    /// 抽出入参后，有刘海 / 无刘海 / 边界三种输入都能单元测试覆盖。
    static func hasNotch(safeAreaTop: CGFloat) -> Bool {
        safeAreaTop >= 24
    }

    static var hasHardwareNotch: Bool {
        hasNotch(safeAreaTop: NSScreen.main?.safeAreaInsets.top ?? 0)
    }

    /// idle 翼条中间留白：真刘海为硬件凹槽预留 184pt；无刘海屏/外接屏
    /// 收成 8pt 弹性间距，让内容紧凑居中、不留死空白。
    static func idleCentreGap(safeAreaTop: CGFloat) -> CGFloat {
        hasNotch(safeAreaTop: safeAreaTop) ? 184 : 8
    }

    static var idleCentreGap: CGFloat {
        idleCentreGap(safeAreaTop: NSScreen.main?.safeAreaInsets.top ?? 0)
    }

    /// Thresholds for "show only when abnormal" idle diagnostics (P0).
    /// Idle no longer carries CPU / memory / network as always-on clutter —
    /// they surface only past these marks, matching the settings copy.
    public enum IslandAttention {
        public static let cpuPercent: Double = 80
        public static let memoryPercent: Double = 85
        public static let networkDownKBps: Double = 100
    }

    /// Idle state carries the clock wing: time / date / weather live on the
    /// idle slab (user request: they leave the expanded hub entirely). The
    /// slab is wide enough for the hardware notch (184pt) plus a right wing
    /// (~150pt) that hosts the row, centred like the notch itself. Constant
    /// width keeps the idle look stable whether or not weather is available.
    static var compactSize: CGSize {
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
    @Published public private(set) var batteryCharging = false
    @Published public private(set) var networkDownKBps: Double = 0
    @Published public private(set) var networkUpKBps: Double = 0
    /// -1 means the output device exposes no master volume; face hides it.
    @Published public private(set) var volumePercent: Double = -1
    @Published public private(set) var volumeMuted: Bool = false
    /// Nil means no weather reading yet (slot off, or location denied) —
    /// the face hides the slot then.
    @Published public private(set) var weatherTempC: Double?
    @Published public private(set) var weatherCode: Int?
    // Sapphire 天气块完整数据：风速 / 湿度 / 体感 / 城市名。
    @Published public private(set) var weatherWindKmh: Double?
    @Published public private(set) var weatherHumidity: Double?
    @Published public private(set) var weatherApparentC: Double?
    @Published public private(set) var weatherCityName: String?

    /// Next-event slot presence — mirrors CalendarService so the expanded
    /// panel reserves width for the cell only when a reading actually exists.
    @Published public private(set) var calendarHasEvent: Bool = false
    /// Refreshed every tick so clock/date slots re-render.
    @Published public private(set) var now: Date = Date()

    @Published public private(set) var expanded: Bool = false
    /// True while the panel was opened (or is held open) by an explicit click.
    /// The face uses it to keep "click again to close" affordances honest.
    @Published public private(set) var pinnedOpen: Bool = false

    // MARK: - Hover interaction

    /// Pure decision core — see IslandHoverStateMachine. All calls happen on
    /// the main thread (onHover callbacks, click gestures, heartbeat timer).
    private var hoverState = IslandHoverStateMachine()
    /// 10 Hz heartbeat driving the state machine's intent/grace deadlines.
    private var hoverHeartbeat: Timer?
    /// Pending open/close half-step (see the two-phase comment in performOpen).
    private var pendingTransition: DispatchWorkItem?
    /// Hover expansion respects the user toggle; intent delay comes from
    /// settings (0.18s default — a sweep across the slab must not pop it).
    private var hoverExpandEnabled: Bool {
        Self.slotEnabled(.islandHoverExpandEnabled, defaultIfUnset: true)
    }
    /// 「锁定时不展开」：锁屏后忽略悬停与点击。默认开启，避免锁屏误触。
    private var noExpandWhenLocked: Bool {
        Self.slotEnabled(.islandNoExpandWhenLocked, defaultIfUnset: true)
    }
    /// 统一动画开关（原 showAnimations / islandAnimationEnabled 合并后的唯一来源）。
    public var animationsEnabled: Bool {
        Self.slotEnabled(.showAnimations, defaultIfUnset: true)
    }
    /// 由 DistributedNotificationCenter 的 com.apple.screenIsLocked/Unlocked 驱动。
    private var screenLocked = false
    private var lockObserver: NSObjectProtocol?
    private var unlockObserver: NSObjectProtocol?

    private func startLockObservers() {
        guard lockObserver == nil else { return }
        let center = DistributedNotificationCenter.default()
        lockObserver = center.addObserver(
            forName: NSNotification.Name("com.apple.screenIsLocked"), object: nil, queue: .main
        ) { [weak self] _ in
            self?.screenLocked = true
            self?.forceCollapsePanel()
        }
        unlockObserver = center.addObserver(
            forName: NSNotification.Name("com.apple.screenIsUnlocked"), object: nil, queue: .main
        ) { [weak self] _ in self?.screenLocked = false }
    }

    private func stopLockObservers() {
        let center = DistributedNotificationCenter.default()
        if let lockObserver { center.removeObserver(lockObserver) }
        if let unlockObserver { center.removeObserver(unlockObserver) }
        lockObserver = nil
        unlockObserver = nil
        screenLocked = false
    }

    private func syncHoverSettings() {
        let delay = UserDefaults.standard.double(forKey: DefaultsKey.islandHoverExpandDelay.rawValue)
        hoverState.setIntentDelay(delay > 0 ? delay : 0.18, now: Date())
    }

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
        startLockObservers()
    }

    override public func stop() throws {
        timer?.invalidate()
        timer = nil
        stopLockObservers()
        hoverHeartbeat?.invalidate()
        hoverHeartbeat = nil
        pendingTransition?.cancel()
        pendingTransition = nil
        weather.setRunning(false)
        CalendarService.shared.setRunning(false)
        panel?.orderOut(nil)
    }

    deinit {
        timer?.invalidate()
        hoverHeartbeat?.invalidate()
        pendingTransition?.cancel()
        stopLockObservers()
    }

    // MARK: - Public API (wired from the island face)

    /// Slab/panel click — routed through the hover state machine so a click
    /// during hover promotes the panel to pinned instead of fighting it.
    public func islandClicked() {
        if screenLocked && noExpandWhenLocked { return }
        runHoverAction(hoverState.click(now: Date()))
    }

    /// SwiftUI .onHover callback from the face.
    public func hoverChanged(_ hovering: Bool) {
        if screenLocked && noExpandWhenLocked { return }
        if hovering {
            guard hoverExpandEnabled else { return }
            syncHoverSettings()
            runHoverAction(hoverState.enterHover(now: Date()))
        } else {
            runHoverAction(hoverState.exitHover(now: Date()))
        }
        ensureHeartbeat()
    }

    /// Immediate close (manual hide / feature stopping) — bypasses grace.
    public func forceCollapsePanel() {
        runHoverAction(hoverState.forceCollapse())
        ensureHeartbeat()
    }

    /// Compatibility shim: AppDelegate's headless verification expands via
    /// click. A second call collapses (state machine: click on pinned closes).
    public func toggleExpanded() {
        if expanded && pinnedOpen {
            forceCollapsePanel()
        } else if !expanded {
            islandClicked()
        }
    }

    /// Execute what the state machine decided. Open/close use the two-phase
    /// window dance (see performOpen/performClose) — content tree changes and
    /// window resizes must never land in the same layout pass.
    private func runHoverAction(_ action: IslandHoverStateMachine.Action) {
        switch action {
        case .none:
            break
        case .expandHover:
            performOpen(pinned: false)
        case .expandPinned:
            // A click is a real user gesture — safe to trigger the weather
            // permission prompt here; hover expansion must never prompt.
            IslandWeatherService.shared?.requestAuthorizationOnUserGesture()
            performOpen(pinned: true)
        case .collapse:
            performClose()
        }
        mirrorHoverState()
    }

    /// Republish state-machine facts the face observes.
    private func mirrorHoverState() {
        pinnedOpen = hoverState.pinned
        ensureHeartbeat()
    }

    /// 10 Hz heartbeat while a deadline is pending; stops fully idle so the
    /// timer never wakes the machine for nothing.
    private func ensureHeartbeat() {
        let needed = hoverState.expanded || hoverState.deadline != nil
        if needed && hoverHeartbeat == nil {
            hoverHeartbeat = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
                guard let self else { return }
                self.runHoverAction(self.hoverState.tick(now: Date()))
            }
        } else if !needed, let t = hoverHeartbeat {
            t.invalidate()
            hoverHeartbeat = nil
        }
    }

    /// Open the panel. AppKit 不允许"内容换树"和"窗口改尺寸"发生在同一个
    /// layout pass：NSHostingView 会在 windowDidLayout 里反过来 setFrame，
    /// 与手动 setFrame 互相触发，最后以 "more Update Constraints passes than
    /// views" 抛异常退出。因此分两步：先改窗口尺寸（内容还是旧的、便宜的
    /// 树），下一拍再换内容；收起时顺序相反。
    private func performOpen(pinned: Bool) {
        pendingTransition?.cancel()
        guard !expanded else { return }
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.applyPanelFrame(expanded: true)
            self.pendingTransition = DispatchWorkItem { [weak self] in
                guard let self else { return }
                let style = IslandTransitionStyle.fromDefaults()
                withAnimation(self.animationsEnabled ? style.open : nil) {
                    self.expanded = true
                }
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.06, execute: self.pendingTransition!)
        }
        pendingTransition = work
        DispatchQueue.main.async(execute: work)
    }

    /// Close the panel — mirror image of performOpen.
    private func performClose() {
        pendingTransition?.cancel()
        guard expanded else { return }
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            let style = IslandTransitionStyle.fromDefaults()
            withAnimation(self.animationsEnabled ? style.close : nil) { self.expanded = false }
            self.pendingTransition = DispatchWorkItem { [weak self] in
                self?.applyPanelFrame(expanded: false)
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.06, execute: self.pendingTransition!)
        }
        pendingTransition = work
        DispatchQueue.main.async(execute: work)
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

    /// 面板刷新间隔（秒），由设置页「通用 → 面板刷新间隔」驱动。
    /// 未设置时保持原有 1 秒节奏；0.25 秒心跳仅在到达间隔时才真正采样。
    public static var monitorRefreshInterval: TimeInterval {
        let raw = UserDefaults.standard.double(forKey: DefaultsKey.monitorRefreshInterval.rawValue)
        return (1...10).contains(raw) ? raw : 1.0
    }
    private var lastRefreshAt: Date = .distantPast

    private func startTimer() {
        guard timer == nil else { return }
        refresh()
        timer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            self?.tickRefresh()
        }
    }

    private func tickRefresh() {
        guard Date().timeIntervalSince(lastRefreshAt) >= Self.monitorRefreshInterval else { return }
        refresh()
    }

    private func refresh() {
        lastRefreshAt = Date()
        let s = metrics.snapshot()
        cpuPercent = s.cpuUsage
        memoryPercent = s.memoryPressure
        networkDownKBps = s.networkDownKBps
        networkUpKBps = s.networkUpKBps
        if s.batteryPercent >= 0 {
            batteryPercent = s.batteryPercent
        }
        batteryCharging = s.batteryCharging
        volumePercent = s.volumePercent
        volumeMuted = s.volumeMuted
        // Weather slot: start/stop the poller to match the toggle, then
        // mirror its readings into published state for the face.
        let wantWeather = Self.slotEnabled(.islandShowWeather, defaultIfUnset: false)
        weather.setRunning(wantWeather)
        weatherTempC = wantWeather ? weather.temperatureC : nil
        weatherCode = wantWeather ? weather.weatherCode : nil
        weatherWindKmh = wantWeather ? weather.windKmh : nil
        weatherHumidity = wantWeather ? weather.humidity : nil
        weatherApparentC = wantWeather ? weather.apparentC : nil
        weatherCityName = wantWeather ? weather.cityName : nil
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
