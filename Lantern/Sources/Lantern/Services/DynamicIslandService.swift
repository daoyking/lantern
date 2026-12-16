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
    @Published public private(set) var weatherWindKmh: Double?
    @Published public private(set) var weatherHumidity: Int?

    /// Next-event slot presence — mirrors CalendarService so the expanded
    /// panel reserves width for the cell only when a reading actually exists.
    @Published public private(set) var calendarHasEvent: Bool = false
    /// Refreshed every tick so clock/date slots re-render.
    @Published public private(set) var now: Date = Date()

    @Published public private(set) var expanded: Bool = false

    // MARK: - Window plumbing (real notch layer)

    /// Owns the hardware-notch window, spring morph, state machine and hover
    /// detection. Replaces the old fixed-size floating NSPanel.
    private var notchController: NotchController?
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
        // NotchController (and its AppKit window) live on the main actor, but
        // this override is nonisolated by the BaseFeatureService contract.
        // Hop explicitly; the metrics timer can start right away.
        Task { @MainActor in
            self.createControllerIfNeeded()
            self.notchController?.start()
        }
        startTimer()
    }

    override public func stop() throws {
        timer?.invalidate()
        timer = nil
        weather.setRunning(false)
        CalendarService.shared.setRunning(false)
        Task { @MainActor in
            self.notchController?.stop()
        }
    }

    deinit {
        timer?.invalidate()
    }

    // MARK: - Public API (wired from the island face)

    /// Toggle full expansion. Delegated to the notch controller's state
    /// machine; `expanded` is kept in sync via the controller callback.
    public func toggleExpanded() {
        Task { @MainActor in
            self.notchController?.toggleExpanded()
        }
    }

    /// Request auto-expansion (used by live activities such as timer/music).
    public func setAutoExpanded(_ active: Bool) {
        Task { @MainActor in
            guard active, let notchController = self.notchController else { return }
            // Auto-expand only lifts a collapsed notch; a click expansion wins.
            notchController.setPointerNear(true)
        }
    }

    /// Apply live appearance changes from Settings. Safe before the island is
    /// started — the shared store is already the controller's source of truth.
    public func applyAppearance() {
        Task { @MainActor in
            self.notchController?.applyAppearance()
        }
    }

    // MARK: - Notch controller setup

    @MainActor
    private func createControllerIfNeeded() {
        guard notchController == nil else { return }
        let controller = NotchController()
        // The stage draws the silhouette; inject the content-only face.
        controller.contentBuilder = { [weak self] in
            guard let self else { return AnyView(EmptyView()) }
            return AnyView(DynamicIslandFace(service: self, notchMode: true))
        }
        // Mirror the controller state into `expanded` so the face's slot
        // logic (hero/chips) and any external observers stay in sync.
        controller.onStateChange = { [weak self] state in
            self?.expanded = (state == .clickExpanded || state == .autoExpanded)
        }
        notchController = controller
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
        weatherWindKmh = wantWeather ? weather.windSpeedKmh : nil
        weatherHumidity = wantWeather ? weather.humidityPercent : nil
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
        now = Date()
    }
}
