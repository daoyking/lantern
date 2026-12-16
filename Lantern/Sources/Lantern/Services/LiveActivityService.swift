// LiveActivityService.swift — Sapphire "Live Activities" page, real local
// system telemetry cards driven by SystemMetrics (public libtop/host_statistics
// via the existing collector). No fake numbers, no upload, no private API.

import Combine
import Foundation

final class LiveActivityService: BaseFeatureService {

    static let shared = LiveActivityService()

    struct Card: Identifiable {
        let id: String
        let title: String
        let value: String
        let detail: String
        let systemImage: String
        let tint: String
    }

    @Published private(set) var cards: [Card] = []
    @Published private(set) var lastSample = Date()
    @Published var isLive = false

    private let metrics = SystemMetrics()
    private var timer: Timer?

    private init() { super.init(feature: .liveActivities) }

    override var isEnabled: Bool { UserDefaults.standard.bool(forKey: "lantern_feature_liveActivities_enabled") }

    var interval: Double {
        get { UserDefaults.standard.object(forKey: "lantern_liveActivity_interval") as? Double ?? 2.0 }
        set { UserDefaults.standard.set(newValue, forKey: "lantern_liveActivity_interval"); objectWillChange.send() }
    }

    func setLive(_ on: Bool) {
        guard on != isLive else { return }
        isLive = on
        if on {
            sample()
            timer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in
                self?.sample()
            }
        } else {
            timer?.invalidate()
            timer = nil
        }
    }

    func sample() {
        let m = metrics.snapshot()
        let pct = { (v: Double) in String(format: "%.0f%%", v) }
        cards = [
            Card(id: "cpu", title: "CPU", value: pct(m.cpuUsage),
                 detail: "实时处理器占用", systemImage: "cpu", tint: "indigo"),
            Card(id: "mem", title: "内存", value: pct(m.memoryPressure),
                 detail: String(format: "%.1f / %.1f GB", m.memoryUsedGB, m.memoryTotalGB),
                 systemImage: "memorychip", tint: "blue"),
            Card(id: "net", title: "网络", value: String(format: "%.0f KB/s", m.networkDownKBps),
                 detail: String(format: "下行 · 上行 %.0f KB/s", m.networkUpKBps),
                 systemImage: "network", tint: "cyan"),
            Card(id: "bat", title: "电池", value: m.batteryPercent < 0 ? "—" : pct(m.batteryPercent),
                 detail: m.batteryPercent < 0 ? "此 Mac 无内置电池" : (m.batteryCharging ? "充电中" : "电池供电"),
                 systemImage: "battery.100", tint: m.batteryCharging ? "green" : "orange"),
            Card(id: "vol", title: "音量", value: pct(m.volumePercent),
                 detail: m.volumeMuted ? "已静音" : "系统输出音量",
                 systemImage: "speaker.wave.2", tint: "purple"),
        ]
        lastSample = Date()
    }
}
