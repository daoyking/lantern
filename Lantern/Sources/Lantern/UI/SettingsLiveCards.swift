// SettingsLiveCards.swift — real-data cards for settings pages that otherwise
// showed only a lone toggle. Every number here comes from the same SystemMetrics
// engine that drives the notch island — nothing is fabricated.
//
// A single sampler is shared by all cards so CPU/network deltas stay correct
// (the first sample establishes a baseline). It polls on the main run loop only
// while a card is on screen, then stops.

import SwiftUI
import AppKit

// MARK: - Shared sampler

private final class MetricsSampler: ObservableObject {
    @Published private(set) var snapshot: MetricSnapshot
    private let engine = SystemMetrics()
    private var timer: Timer?
    private var subscribers = 0

    static let shared = MetricsSampler()

    private init() {
        self.snapshot = engine.snapshot()
    }

    /// One sampler serves many cards; ref-count so polling lives exactly as
    /// long as at least one card is visible.
    func acquire() {
        subscribers += 1
        startIfNeeded()
    }

    func release() {
        subscribers = max(0, subscribers - 1)
        if subscribers == 0 { stop() }
    }

    func refresh() {
        snapshot = engine.snapshot()
    }

    private func startIfNeeded() {
        guard timer == nil else { return }
        refresh()
        timer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { [weak self] _ in
            DispatchQueue.main.async { self?.refresh() }
        }
    }

    private func stop() {
        timer?.invalidate()
        timer = nil
    }
}

// MARK: - Full system metrics (monitoring)

struct LiveMetricsCard: View {
    @StateObject private var sampler = MetricsSampler.shared

    var body: some View {
        let s = sampler.snapshot
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("实时系统指标", systemImage: "waveform.path.ecg")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.white.opacity(0.7))
                Spacer()
                Button { sampler.refresh() } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 11))
                }
                .buttonStyle(.plain)
                .foregroundStyle(.blue)
            }

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                MetricTile(title: "CPU", value: String(format: "%.1f%%", s.cpuUsage),
                           detail: "host_cpu_load_info", color: .red)
                MetricTile(title: "内存", value: String(format: "%.1f%%", s.memoryPressure),
                           detail: String(format: "%.1f / %.1f GB", s.memoryUsedGB, s.memoryTotalGB), color: .orange)
                MetricTile(title: "网络 ↓", value: String(format: "%.0f KB/s", s.networkDownKBps),
                           detail: "下行速率", color: .blue)
                MetricTile(title: "网络 ↑", value: String(format: "%.0f KB/s", s.networkUpKBps),
                           detail: "上行速率", color: .cyan)
            }

            Text("数据来源：mach host_statistics，与刘海监控同源 · 每 2 秒刷新")
                .font(.system(size: 10))
                .foregroundStyle(.white.opacity(0.35))
        }
        .onAppear { sampler.acquire() }
        .onDisappear { sampler.release() }
    }
}

// MARK: - Battery (battery page)

struct LiveBatteryCard: View {
    @StateObject private var sampler = MetricsSampler.shared

    var body: some View {
        let s = sampler.snapshot
        VStack(alignment: .leading, spacing: 12) {
            if s.batteryPercent < 0 {
                HStack(spacing: 10) {
                    Image(systemName: "desktopcomputer")
                        .font(.system(size: 22))
                        .foregroundStyle(.white.opacity(0.6))
                    VStack(alignment: .leading, spacing: 2) {
                        Text("这台 Mac 没有内置电池")
                            .font(.system(size: 13, weight: .medium))
                        Text("台式机无电池读数，改用电源适配器供电。")
                            .font(.system(size: 11))
                            .foregroundStyle(.white.opacity(0.5))
                    }
                }
            } else {
                HStack(alignment: .center, spacing: 16) {
                    ZStack {
                        Circle().stroke(Color.white.opacity(0.12), lineWidth: 8)
                        Circle()
                            .trim(from: 0, to: CGFloat(max(0, min(100, s.batteryPercent)) / 100))
                            .stroke(s.batteryCharging ? Color.green : Color.blue,
                                    style: StrokeStyle(lineWidth: 8, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                        Text("\(Int(s.batteryPercent))%")
                            .font(.system(size: 20, weight: .semibold))
                    }
                    .frame(width: 72, height: 72)

                    VStack(alignment: .leading, spacing: 6) {
                        Label(s.batteryCharging ? "正在充电" : "电池供电",
                              systemImage: s.batteryCharging ? "bolt.fill" : "battery.100")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(s.batteryCharging ? .green : .white.opacity(0.85))
                        Text("实时读取 IOPMPowerSource，充电状态每 2 秒更新。")
                            .font(.system(size: 11))
                            .foregroundStyle(.white.opacity(0.5))
                    }
                }
            }
        }
        .onAppear { sampler.acquire() }
        .onDisappear { sampler.release() }
    }
}

// MARK: - Widget slot preview (widgets page)

struct LiveWidgetPreviewCard: View {
    @StateObject private var sampler = MetricsSampler.shared

    var body: some View {
        let s = sampler.snapshot
        VStack(alignment: .leading, spacing: 10) {
            Text("这些实时值会出现在刘海的对应槽位")
                .font(.system(size: 11))
                .foregroundStyle(.white.opacity(0.5))
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                SlotChip(label: "CPU", value: String(format: "%.0f%%", s.cpuUsage), icon: "cpu")
                SlotChip(label: "内存", value: String(format: "%.0f%%", s.memoryPressure), icon: "memorychip")
                SlotChip(label: "电量", value: s.batteryPercent < 0 ? "—" : "\(Int(s.batteryPercent))%", icon: "battery.100")
                SlotChip(label: "音量", value: s.volumePercent < 0 ? "—" : "\(Int(s.volumePercent))%", icon: "speaker.wave.2")
            }
        }
        .onAppear { sampler.acquire() }
        .onDisappear { sampler.release() }
    }
}

// MARK: - Dock real state (dock page)

struct DockStateCard: View {
    private let autohide = SystemDefaults.read(domain: "com.apple.dock", key: "autohide")
    private let minimize = SystemDefaults.read(domain: "com.apple.dock", key: "minimize-to-application")
    private let tilesize = SystemDefaults.read(domain: "com.apple.dock", key: "tilesize")

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("从 com.apple.dock 实时读取，反映 macOS 当前真实设置")
                .font(.system(size: 11))
                .foregroundStyle(.white.opacity(0.5))
            StateRow(label: "自动隐藏 Dock", value: boolText(autohide))
            StateRow(label: "点击最小化到所属 App", value: boolText(minimize))
            StateRow(label: "图标大小", value: tilesize.map { "\($0) pt" } ?? "默认（未设置）")
            HStack(spacing: 8) {
                Button("开启自动隐藏") { DockSettings.setAutoHide(true) }
                Button("关闭自动隐藏") { DockSettings.setAutoHide(false) }
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .font(.system(size: 11))
            Text("修改会立即重启 Dock 生效；值为空表示该项从未被设置，走系统默认。")
                .font(.system(size: 10))
                .foregroundStyle(.white.opacity(0.35))
        }
    }

    private func boolText(_ raw: String?) -> String {
        guard let raw else { return "默认（未设置）" }
        return raw == "1" ? "已开启" : "已关闭"
    }
}

// MARK: - Input real state (mouse page)

struct InputStateCard: View {
    private let natural = SystemDefaults.read(domain: "NSGlobalDomain", key: "com.apple.swipescrolldirection")
    private let pointer = SystemDefaults.read(domain: "NSGlobalDomain", key: "com.apple.mouse.scaling")
    private let keyRepeat = SystemDefaults.read(domain: "NSGlobalDomain", key: "KeyRepeat")

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("从 NSGlobalDomain 实时读取当前输入偏好")
                .font(.system(size: 11))
                .foregroundStyle(.white.opacity(0.5))
            StateRow(label: "自然滚动方向", value: boolText(natural))
            StateRow(label: "指针速度", value: pointer.map { "\($0)" } ?? "默认（未设置）")
            StateRow(label: "按键重复间隔", value: keyRepeat.map { "\($0)" } ?? "默认（未设置）")
            Text("""
            侧栏「滚动方向」开关通过事件钳制实时反转滚动，不改动这里的系统偏好；关闭后恢复系统原样。指针速度在较新 macOS 上需在系统设置里调整。
            """)
            .font(.system(size: 10))
            .foregroundStyle(.white.opacity(0.35))
        }
    }

    private func boolText(_ raw: String?) -> String {
        guard let raw else { return "默认（未设置）" }
        return raw == "1" ? "已开启" : "已关闭"
    }
}

// MARK: - Window state (snapZones / systemEnhance)

struct WindowStateCard: View {
    private let count: Int
    private let activeApp: String?

    init() {
        // Read WindowServer directly — no feature service instance required.
        let sources = CGWindowListCopyWindowInfo(
            [.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID
        ) as? [[String: Any]] ?? []
        self.count = sources.filter {
            ($0[kCGWindowLayer as String] as? Int ?? -1) == 0
        }.count
        self.activeApp = NSWorkspace.shared.frontmostApplication?.localizedName
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("从 WindowServer 实时读取，非模拟数据")
                .font(.system(size: 11))
                .foregroundStyle(.white.opacity(0.5))
            StateRow(label: "当前可见窗口", value: "\(count)")
            StateRow(label: "前台应用", value: activeApp ?? "无")
            Text("窗口吸附作用于当前前台窗口；启用下方开关后，用快捷键把窗口吸附到屏幕半区或四分位。")
                .font(.system(size: 10))
                .foregroundStyle(.white.opacity(0.35))
        }
    }
}

// MARK: - Small building blocks

private struct StateRow: View {
    let label: String
    let value: String
    var body: some View {
        HStack {
            Text(label).font(.system(size: 12)).foregroundStyle(.white.opacity(0.8))
            Spacer()
            Text(value).font(.system(size: 12)).foregroundStyle(.white.opacity(0.55))
        }
        .padding(.vertical, 3)
    }
}

private struct MetricTile: View {
    let title: String
    let value: String
    let detail: String
    let color: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.system(size: 11))
                .foregroundStyle(.white.opacity(0.5))
            Text(value)
                .font(.system(size: 18, weight: .semibold, design: .rounded))
                .foregroundStyle(color)
                .lineLimit(1)
            Text(detail)
                .font(.system(size: 9))
                .foregroundStyle(.white.opacity(0.35))
                .lineLimit(1)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white.opacity(0.05))
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}

private struct SlotChip: View {
    let label: String
    let value: String
    let icon: String

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 12))
                .foregroundStyle(.white.opacity(0.6))
            Text(label).font(.system(size: 11)).foregroundStyle(.white.opacity(0.6))
            Spacer()
            Text(value).font(.system(size: 12, weight: .semibold)).foregroundStyle(.white.opacity(0.9))
        }
        .padding(.horizontal, 10).padding(.vertical, 8)
        .background(Color.white.opacity(0.05))
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}
