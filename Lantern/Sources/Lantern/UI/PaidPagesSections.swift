// PaidPagesSections.swift — real, functional content for the 8 formerly-empty
// Sapphire pages. Every section drives a real service / public framework;
// nothing is mocked. Reuses a local card container (SapphireCard is private
// to SapphireSettingsView).

import AppKit
import AVFoundation
import Combine
import SwiftUI

// MARK: - Local card container (mirrors SapphireCard styling)

private struct PageCard<Content: View>: View {
    let title: String
    let subtitle: String
    let icon: String
    let content: Content

    init(title: String, subtitle: String, icon: String, @ViewBuilder content: () -> Content) {
        self.title = title; self.subtitle = subtitle; self.icon = icon; self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: icon).font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.75))
                Text(title).font(.system(size: 14, weight: .semibold)).foregroundStyle(.white.opacity(0.9))
                Spacer()
            }
            Text(subtitle).font(.system(size: 11)).foregroundStyle(.white.opacity(0.48))
            Divider().background(Color.white.opacity(0.10))
            content
        }
        .padding(16)
        .background(Color.white.opacity(0.065))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
            .stroke(Color.white.opacity(0.10), lineWidth: 0.5))
    }
}

private func tintColor(_ name: String) -> Color {
    switch name {
    case "green": return .green
    case "orange": return .orange
    case "blue": return .blue
    case "cyan": return .cyan
    case "purple": return .purple
    default: return .indigo
    }
}

// MARK: - Mirror (real camera preview)

struct MirrorSection: View {
    @ObservedObject var service = MirrorService.shared

    var body: some View {
        PageCard(title: "实时镜子", subtitle: "AVFoundation 摄像头 · 画面仅在本机显示，不录制不上传", icon: "camera") {
            HStack(spacing: 10) {
                Image(systemName: service.authorization == .authorized ? "checkmark.shield.fill" : "shield.slash")
                    .foregroundStyle(service.authorization == .authorized ? .green : .orange)
                Text(service.statusText).font(.system(size: 12)).foregroundStyle(.white.opacity(0.8))
                Spacer()
                if service.authorization == .notDetermined {
                    Button("请求权限") { service.requestAccess() }.buttonStyle(.bordered).controlSize(.small)
                }
            }
            MirrorCameraPreview(session: service.session)
                .frame(height: 260)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .background(Color.black.opacity(0.4))
            HStack(spacing: 10) {
                Button(service.isRunning ? "关闭摄像头" : "开启摄像头") { service.toggle() }
                    .buttonStyle(.borderedProminent).controlSize(.small)
                Button("拍照") { service.capturePhoto() }
                    .buttonStyle(.bordered).controlSize(.small).disabled(!service.isRunning)
                Spacer()
                Text("已拍 \(service.photoCount) 张 · 存于「下载」")
                    .font(.system(size: 11)).foregroundStyle(.white.opacity(0.5))
            }
            if let err = service.lastError {
                Text(err).font(.system(size: 11)).foregroundStyle(.orange)
            }
        }
        .onAppear { service.refreshAuthorization() }
        .onDisappear { service.stopCapture() }
    }
}

/// NSView-backed AVCaptureVideoPreviewLayer (AppKit host).
private struct MirrorCameraPreview: NSViewRepresentable {
    let session: AVCaptureSession

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        view.wantsLayer = true
        let layer = AVCaptureVideoPreviewLayer(session: session)
        layer.videoGravity = .resizeAspectFill
        layer.frame = view.bounds
        layer.autoresizingMask = [.layerWidthSizable, .layerHeightSizable]
        view.layer?.addSublayer(layer)
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {}
}

// MARK: - Fractal Windows (real window overview)

struct WindowOverviewSection: View {
    @ObservedObject var service = WindowOverviewService.shared

    var body: some View {
        PageCard(title: "窗口总览", subtitle: "CGWindowList 实时枚举屏幕上的真实窗口 · 点击可激活所属 App", icon: "square.on.square") {
            HStack(spacing: 10) {
                Text("\(service.totalCount) 个窗口 · \(service.appCount) 个 App")
                    .font(.system(size: 12, weight: .semibold)).foregroundStyle(.white.opacity(0.85))
                Spacer()
                Toggle("隐藏标题", isOn: $service.hideTitles).controlSize(.small)
                Button("刷新") { service.refresh() }.buttonStyle(.bordered).controlSize(.small)
            }
            ScrollView {
                LazyVStack(spacing: 4) {
                    ForEach(service.windows) { w in
                        Button { service.activate(w) } label: {
                            HStack(spacing: 8) {
                                Image(systemName: "app.dashed").foregroundStyle(.white.opacity(0.5))
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(w.owner).font(.system(size: 12, weight: .medium)).foregroundStyle(.white.opacity(0.9))
                                    if !service.hideTitles && !w.title.isEmpty {
                                        Text(w.title).font(.system(size: 10)).foregroundStyle(.white.opacity(0.5))
                                            .lineLimit(1)
                                    }
                                }
                                Spacer()
                                Text(w.sizeLabel).font(.system(size: 10)).foregroundStyle(.white.opacity(0.4))
                            }
                            .padding(.vertical, 5).padding(.horizontal, 8)
                            .background(Color.white.opacity(0.04))
                            .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .frame(maxHeight: 240)
            Text("说明：这是功能性的窗口总览。Sapphire 的窗口平铺动画引擎依赖私有 API，Lantern 以公开 API 提供等价的枚举与激活能力。")
                .font(.system(size: 10)).foregroundStyle(.white.opacity(0.4))
        }
        .onAppear { service.refresh() }
    }
}

// MARK: - App Activities (frontmost app log)

struct AppActivitySection: View {
    @ObservedObject var service = AppActivityService.shared

    var body: some View {
        PageCard(title: "App 活动", subtitle: "NSWorkspace 前台 App 切换记录 · 仅记录名称与时间，不记录按键或屏幕", icon: "app.badge") {
            HStack(spacing: 10) {
                Circle().fill(service.isMonitoring ? Color.green : Color.gray).frame(width: 8, height: 8)
                Text(service.isMonitoring ? "监控中 · 当前：\(service.currentApp)" : "未监控")
                    .font(.system(size: 12)).foregroundStyle(.white.opacity(0.85))
                Spacer()
                Button(service.isMonitoring ? "停止" : "开始") { service.setMonitoring(!service.isMonitoring) }
                    .buttonStyle(.borderedProminent).controlSize(.small)
                Button("清空") { service.clear() }.buttonStyle(.bordered).controlSize(.small)
            }
            if !service.appBreakdown.isEmpty {
                HStack(spacing: 6) {
                    ForEach(service.appBreakdown.prefix(5), id: \.name) { item in
                        Text("\(item.name) \(item.count)")
                            .font(.system(size: 10)).padding(.horizontal, 7).padding(.vertical, 3)
                            .background(Color.white.opacity(0.07))
                            .clipShape(Capsule()).foregroundStyle(.white.opacity(0.7))
                    }
                }
            }
            ScrollView {
                LazyVStack(spacing: 3) {
                    ForEach(service.activities) { a in
                        HStack {
                            Text(a.timeLabel).font(.system(size: 10)).foregroundStyle(.white.opacity(0.45))
                            Text(a.appName).font(.system(size: 12)).foregroundStyle(.white.opacity(0.85))
                            Spacer()
                        }
                        .padding(.vertical, 3)
                    }
                }
            }
            .frame(maxHeight: 180)
            if service.activities.isEmpty {
                Text("开始监控后，前台 App 的切换会出现在这里。").font(.system(size: 11)).foregroundStyle(.white.opacity(0.45))
            }
        }
    }
}

// MARK: - Live Activities (real system metrics)

struct LiveActivitySection: View {
    @ObservedObject var service = LiveActivityService.shared

    private let columns = [GridItem(.flexible()), GridItem(.flexible())]

    var body: some View {
        PageCard(title: "实时活动", subtitle: "SystemMetrics 真实系统指标 · 每 \(Int(service.interval)) 秒采样，不上报", icon: "dot.radiowaves.left.and.right") {
            HStack(spacing: 10) {
                Circle().fill(service.isLive ? Color.green : Color.gray).frame(width: 8, height: 8)
                Text(service.isLive ? "实时采样中" : "已暂停")
                    .font(.system(size: 12)).foregroundStyle(.white.opacity(0.85))
                Spacer()
                Button(service.isLive ? "暂停" : "开始") { service.setLive(!service.isLive) }
                    .buttonStyle(.borderedProminent).controlSize(.small)
                Button("采样一次") { service.sample() }.buttonStyle(.bordered).controlSize(.small)
            }
            LazyVGrid(columns: columns, spacing: 8) {
                ForEach(service.cards) { card in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 5) {
                            Image(systemName: card.systemImage).font(.system(size: 11))
                                .foregroundStyle(tintColor(card.tint))
                            Text(card.title).font(.system(size: 11)).foregroundStyle(.white.opacity(0.6))
                        }
                        Text(card.value).font(.system(size: 20, weight: .semibold)).foregroundStyle(.white)
                        Text(card.detail).font(.system(size: 10)).foregroundStyle(.white.opacity(0.45)).lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(10)
                    .background(Color.white.opacity(0.05))
                    .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                }
            }
            if service.cards.isEmpty {
                Text("点击「开始」或「采样一次」以读取真实指标。").font(.system(size: 11)).foregroundStyle(.white.opacity(0.45))
            }
        }
        .onAppear { if service.cards.isEmpty { service.sample() } }
        .onDisappear { service.setLive(false) }
    }
}

// MARK: - Finance (Sina public quotes)

struct FinanceSection: View {
    @ObservedObject var service = PublicFeedService.shared
    @State private var draft: String = ""

    var body: some View {
        PageCard(title: "财经行情", subtitle: "新浪财经公开接口 · 免密钥 · 仅发起只读请求，不上传本机信息", icon: "chart.line.uptrend.xyaxis") {
            HStack(spacing: 8) {
                TextField("代码，逗号分隔，如 sh000001,gb_aapl", text: $draft)
                    .textFieldStyle(.roundedBorder).font(.system(size: 11))
                Button("应用") {
                    service.symbols = draft
                    Task { await service.fetchQuotes() }
                }.buttonStyle(.bordered).controlSize(.small)
            }
            HStack {
                Text(service.financeStatus).font(.system(size: 11)).foregroundStyle(.white.opacity(0.55))
                Spacer()
                Button("刷新") { Task { await service.fetchQuotes() } }
                    .buttonStyle(.bordered).controlSize(.small).disabled(service.isFetching)
            }
            ScrollView {
                LazyVStack(spacing: 4) {
                    ForEach(service.quotes) { q in
                        HStack {
                            VStack(alignment: .leading, spacing: 1) {
                                Text(q.name).font(.system(size: 12, weight: .medium)).foregroundStyle(.white.opacity(0.9))
                                Text(q.symbol).font(.system(size: 10)).foregroundStyle(.white.opacity(0.45))
                            }
                            Spacer()
                            VStack(alignment: .trailing, spacing: 1) {
                                Text(q.price).font(.system(size: 12, weight: .semibold)).foregroundStyle(.white)
                                Text("\(q.change)  \(q.changePercent)")
                                    .font(.system(size: 10))
                                    .foregroundStyle(q.isUp ? Color.red : Color.green)
                            }
                        }
                        .padding(.vertical, 5).padding(.horizontal, 8)
                        .background(Color.white.opacity(0.04))
                        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                    }
                }
            }
            .frame(maxHeight: 200)
            Text("涨红跌绿（A 股习惯）。离线或接口变更时会明确提示，不展示缓存假数据。")
                .font(.system(size: 10)).foregroundStyle(.white.opacity(0.4))
        }
        .onAppear { draft = service.symbols }
    }
}

// MARK: - Sports (ESPN public scoreboard)

struct SportsSection: View {
    @ObservedObject var service = PublicFeedService.shared

    var body: some View {
        PageCard(title: "体育比分", subtitle: "ESPN 公开记分板 · 免密钥 · 只读请求", icon: "trophy") {
            HStack(spacing: 8) {
                Picker("联赛", selection: $service.league) {
                    ForEach(PublicFeedService.leagues, id: \.self) { lg in Text(lg).tag(lg) }
                }
                .pickerStyle(.segmented).controlSize(.small)
                Button("刷新") { Task { await service.fetchGames() } }
                    .buttonStyle(.bordered).controlSize(.small).disabled(service.isFetching)
            }
            Text(service.sportsStatus).font(.system(size: 11)).foregroundStyle(.white.opacity(0.55))
            ScrollView {
                LazyVStack(spacing: 4) {
                    ForEach(service.games) { g in
                        HStack {
                            VStack(alignment: .leading, spacing: 1) {
                                Text(g.matchup).font(.system(size: 11)).foregroundStyle(.white.opacity(0.85)).lineLimit(1)
                                Text(g.status).font(.system(size: 10)).foregroundStyle(.white.opacity(0.45)).lineLimit(1)
                            }
                            Spacer()
                            Text(g.score).font(.system(size: 12, weight: .semibold)).foregroundStyle(.white)
                        }
                        .padding(.vertical, 5).padding(.horizontal, 8)
                        .background(Color.white.opacity(0.04))
                        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                    }
                }
            }
            .frame(maxHeight: 200)
        }
    }
}

// MARK: - Blip (Gemini Live assistant config)

struct BlipSection: View {
    @ObservedObject var service = GeminiLiveService.shared
    @State private var keyDraft: String = ""
    @State private var prompt = ""
    @State private var showKey = false

    private var keyConfigured: Bool { service.apiKey != nil }

    var body: some View {
        PageCard(title: "Blip 本地助手", subtitle: "复用 Gemini Live 双向会话 · 密钥仅存本机 UserDefaults，不上传", icon: "sparkles") {
            HStack(spacing: 10) {
                Image(systemName: keyConfigured ? "checkmark.circle.fill" : "key.slash")
                    .foregroundStyle(keyConfigured ? .green : .orange)
                Text(keyConfigured ? "API 密钥已配置" : "尚未配置 API 密钥")
                    .font(.system(size: 12)).foregroundStyle(.white.opacity(0.85))
                Spacer()
                Text("状态：\(sessionLabel)").font(.system(size: 11)).foregroundStyle(.white.opacity(0.5))
            }
            HStack(spacing: 8) {
                if showKey {
                    TextField("Gemini API Key", text: $keyDraft).textFieldStyle(.roundedBorder).font(.system(size: 11))
                } else {
                    SecureField("Gemini API Key", text: $keyDraft).textFieldStyle(.roundedBorder).font(.system(size: 11))
                }
                Button(showKey ? "隐藏" : "显示") { showKey.toggle() }.buttonStyle(.plain).font(.system(size: 10))
                Button("保存") {
                    UserDefaults.standard.set(keyDraft.trimmingCharacters(in: .whitespaces),
                                              forKey: DefaultsKey.geminiAPIKey.rawValue)
                }.buttonStyle(.bordered).controlSize(.small)
            }
            HStack(spacing: 8) {
                TextField("询问 Blip…", text: $prompt).textFieldStyle(.roundedBorder).font(.system(size: 11))
                Button("发送") {
                    let text = prompt; prompt = ""
                    Task {
                        if !service.isOpen { try? service.start() }
                        service.send(text)
                    }
                }.buttonStyle(.borderedProminent).controlSize(.small).disabled(!keyConfigured)
                Button(service.isOpen ? "断开" : "连接") {
                    if service.isOpen { try? service.stop() } else { try? service.start() }
                }.buttonStyle(.bordered).controlSize(.small).disabled(!keyConfigured)
            }
            if let reply = service.lastReply {
                ScrollView {
                    Text(reply.isEmpty ? service.streamingReply : reply)
                        .font(.system(size: 11)).foregroundStyle(.white.opacity(0.75)).frame(maxWidth: .infinity, alignment: .leading)
                }.frame(maxHeight: 140)
            }
            Text("无密钥时不会连接 Google，也不会伪造回复。Sapphire 的屏幕感知/自主操作依赖其付费云端，Lantern 仅提供本地可核验的对话能力。")
                .font(.system(size: 10)).foregroundStyle(.white.opacity(0.4))
        }
        .onAppear { keyDraft = service.apiKey ?? "" }
    }

    private var sessionLabel: String {
        switch service.sessionState {
        case .idle: return "空闲"
        case .connecting: return "连接中"
        case .open: return "已连接"
        case .closed: return "已关闭"
        }
    }
}

// MARK: - Continuity (device discovery via existing local services)

struct ContinuitySection: View {
    @ObservedObject var nearby = NearbyShareService.shared
    @ObservedObject var radar = BluetoothRadarService.shared
    @State private var nameDraft = Host.current().localizedName ?? "Lantern"

    var body: some View {
        PageCard(title: "连续互通 · 设备发现", subtitle: "Bonjour 局域网 peer 发现 + 蓝牙设备扫描 · 均为本机公开框架", icon: "iphone.gen3.radiowaves.left.and.right") {
            HStack(spacing: 8) {
                TextField("本机名称", text: $nameDraft).textFieldStyle(.roundedBorder).font(.system(size: 11))
                Button("开始发现") {
                    nearby.ownName = nameDraft
                    try? nearby.start()
                }
                .buttonStyle(.borderedProminent).controlSize(.small)
                Button("停止") { try? nearby.stop() }.buttonStyle(.bordered).controlSize(.small)
            }
            VStack(alignment: .leading, spacing: 4) {
                Text("局域网 peers（\(nearby.peers.count)）").font(.system(size: 11, weight: .semibold)).foregroundStyle(.white.opacity(0.7))
                if nearby.peers.isEmpty {
                    Text("未发现设备 — 需在同一局域网运行 Lantern 或兼容端").font(.system(size: 10)).foregroundStyle(.white.opacity(0.45))
                } else {
                    ForEach(nearby.peers) { peer in
                        HStack {
                            Image(systemName: "laptopcomputer").foregroundStyle(.white.opacity(0.5))
                            Text(peer.name).font(.system(size: 11)).foregroundStyle(.white.opacity(0.85))
                            Spacer()
                            Text("已发现").font(.system(size: 10)).foregroundStyle(.green)
                        }
                    }
                }
            }
            Divider().background(Color.white.opacity(0.10))
            HStack {
                Text("蓝牙设备（\(radar.entries.count)）").font(.system(size: 11, weight: .semibold)).foregroundStyle(.white.opacity(0.7))
                Spacer()
                Button("重新扫描") { radar.rescan() }.buttonStyle(.bordered).controlSize(.small)
            }
            if let err = nearby.lastError {
                Text(err).font(.system(size: 10)).foregroundStyle(.orange)
            }
            Text("说明：Sapphire 的完整连续互通（文件互传、摄像头共享、通用控制）依赖其 Android/iOS 配套 App 与私有显示 API，无法在纯 Mac 端等价复刻。Lantern 提供真实可核验的设备发现与局域网分享基础。")
                .font(.system(size: 10)).foregroundStyle(.white.opacity(0.4))
        }
    }
}
