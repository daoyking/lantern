// SettingsLiveContent.swift — 设置页真实数据视图。
//
// 覆盖原 Sapphire 信息架构里 6 个只有占位文案的页面：
// App 活动 / 文件操作进度 / 连续互通 / 镜子 / Fractal Windows / 应用锁。
// 每个视图只读公开 API 或复用已有真实服务，绝不堆假开关。

import SwiftUI
import AppKit
import AVFoundation

// MARK: - 可复用小组件

/// 卡片内的一条「标签 — 值」。
struct ShellStatRow: View {
    let label: String
    var value: String
    var mono: Bool = false

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(label).font(.system(size: 12)).foregroundStyle(Color.shellTextSecondary)
            Spacer(minLength: 10)
            Text(value)
                .font(.system(size: 12).monospacedDigit())
                .foregroundStyle(Color.primary.opacity(0.85))
                .lineLimit(1)
        }
        .padding(.vertical, 3)
    }
}

// MARK: - 1. App 活动

struct LiveAppActivityContent: View {
    @ObservedObject private var service = AppActivityService.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            ShellPageHeader(
                title: "App 活动",
                subtitle: "记录前台 App 的切换，只保留名称与时间，不记录按键或屏幕内容。"
            )

            ShellCard(padding: 0) {
                VStack(spacing: 0) {
                    ShellRow(title: "活动监控", desc: service.isMonitoring
                        ? "正在记录前台应用切换。"
                        : "开启后开始记录，关闭即停止。") {
                        if service.isMonitoring {
                            Text("运行中").font(.system(size: 12)).foregroundStyle(.green)
                        } else {
                            Text("已停止").font(.system(size: 12)).foregroundStyle(Color.shellTextSecondary)
                        }
                    }
                    HStack(spacing: 8) {
                        Button(service.isMonitoring ? "停止监控" : "开始监控") {
                            service.isMonitoring ? service.stopMonitoring() : service.startMonitoring()
                        }
                        .controlSize(.small)
                        Button("清空记录") { service.clear() }
                        .controlSize(.small)
                        .disabled(service.activities.isEmpty)
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 12)
                }
            }

            ShellSectionTitle(text: "当前会话")
            ShellCard(padding: 0) {
                VStack(spacing: 0) {
                    ShellStatRow(label: "前台应用", value: service.currentApp)
                    ShellStatRow(label: "切换次数", value: "\(service.activities.count)")
                    ShellStatRow(label: "不同应用", value: "\(service.appBreakdown.count)")
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }

            if !service.appBreakdown.isEmpty {
                ShellSectionTitle(text: "应用排行（按激活次数）")
                ShellCard(padding: 0) {
                    VStack(spacing: 0) {
                        ForEach(Array(service.appBreakdown.prefix(8)), id: \.name) { item in
                            ShellStatRow(label: item.name, value: "\(item.count) 次")
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                }
            }

            if !service.activities.isEmpty {
                ShellSectionTitle(text: "最近切换")
                ShellCard(padding: 0) {
                    VStack(spacing: 0) {
                        ForEach(Array(service.activities.prefix(10))) { activity in
                            ShellStatRow(label: "\(activity.timeLabel)  \(activity.appName)",
                                         value: activity.bundleID ?? "")
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                }
            }

            ShellNote(icon: "hand.raised", text: "数据只保存在本机内存，退出应用即清空；使用 NSWorkspace 公开通知，无需辅助功能权限。")
        }
        .onAppear { service.startMonitoring() }
    }
}

// MARK: - 2. 文件操作进度

struct LiveFileProgressContent: View {
    @ObservedObject private var downloads = DownloadMonitorService.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            ShellPageHeader(
                title: "文件操作进度",
                subtitle: "读取下载目录里最近的文件与进行中的浏览器下载。"
            )

            ShellCard(padding: 0) {
                VStack(spacing: 0) {
                    ShellRow(title: "下载监控", desc: "扫描 ~/Downloads，展示最近 24 小时的文件。") {
                        Button("刷新") { downloads.refresh() }
                            .controlSize(.small)
                    }
                }
                .padding(.horizontal, 16)
            }

            if downloads.accessDenied {
                ShellNote(icon: "lock", text: "无法访问下载目录。请在系统设置中授予「文件与文件夹 → 下载文件夹」权限后重试。")
            } else if downloads.items.isEmpty {
                ShellCard {
                    HStack(spacing: 10) {
                        Image(systemName: "tray").font(.system(size: 20))
                            .foregroundStyle(Color.shellTextTertiary)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("暂无最近文件").font(.system(size: 13, weight: .medium))
                            Text("下载或拖入文件后，这里会显示进度与大小。")
                                .font(.system(size: 11.5)).foregroundStyle(Color.shellTextSecondary)
                        }
                    }
                }
            } else {
                ShellSectionTitle(text: "最近文件（\(downloads.items.count)）")
                ShellCard(padding: 0) {
                    VStack(spacing: 0) {
                        ForEach(downloads.items) { item in
                            HStack(spacing: 8) {
                                Image(systemName: item.isPartial
                                      ? "arrow.down.circle.dotted"
                                      : "doc.fill")
                                    .font(.system(size: 12))
                                    .foregroundStyle(item.isPartial ? Color.shellAccent : Color.shellTextSecondary)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.name).font(.system(size: 12)).lineLimit(1)
                                    Text("\(DownloadMonitorService.formatSize(item.sizeBytes)) · \(item.isPartial ? "下载中" : "已完成")")
                                        .font(.system(size: 10.5)).foregroundStyle(Color.shellTextTertiary)
                                }
                                Spacer(minLength: 8)
                                Button("打开") { downloads.open(item) }
                                    .controlSize(.small)
                                Button { downloads.reveal(item) } label: {
                                    Image(systemName: "magnifyingglass")
                                }
                                .buttonStyle(.plain)
                                .help("在访达中显示")
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 8)
                            Divider().foregroundStyle(Color.shellBorder)
                        }
                    }
                    .padding(.vertical, 4)
                }
            }

            ShellNote(text: "Finder 拖放与 App 内部复制没有公开进度事件，因此这里以下载目录的真实文件为准；进行中的浏览器下载（.download/.part）会标注「下载中」。")
        }
        .onAppear { downloads.refresh() }
    }
}

// MARK: - 3. 连续互通

struct LiveContinuityContent: View {
    @ObservedObject private var nearby = NearbyShareService.shared
    @AppStorage(DefaultsKey.featureEnabledKey("nearbyShare")) private var nearbyEnabled = false
    @State private var shareText = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            ShellPageHeader(
                title: "连续互通",
                subtitle: "在同一局域网的 NotchIsle 设备之间接力文本与剪贴板。"
            )

            ShellCard(padding: 0) {
                VStack(spacing: 0) {
                    ShellToggleRow(
                        title: "启用附近接力",
                        desc: nearbyEnabled ? "正在广播与扫描附近的 NotchIsle 设备。" : "开启后在本机局域网广播服务。",
                        isOn: $nearbyEnabled
                    )
                    HStack(spacing: 8) {
                        TextField("要发送的文本…", text: $shareText)
                            .textFieldStyle(.roundedBorder)
                            .font(.system(size: 12))
                        Button("发送") {
                            if let first = nearby.peers.first, !shareText.isEmpty {
                                nearby.sendText(shareText, to: first.id)
                                shareText = ""
                            }
                        }
                        .controlSize(.small)
                        .disabled(nearby.peers.isEmpty || shareText.isEmpty)
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 12)
                }
            }

            ShellSectionTitle(text: "附近设备（\(nearby.peers.count)）")
            ShellCard(padding: 0) {
                VStack(spacing: 0) {
                    if nearby.peers.isEmpty {
                        HStack(spacing: 8) {
                            Image(systemName: "antenna.radiowaves.left.and.right")
                                .foregroundStyle(Color.shellTextTertiary)
                            Text(nearbyEnabled ? "正在扫描…" : "开启接力后开始扫描。")
                                .font(.system(size: 12)).foregroundStyle(Color.shellTextSecondary)
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                    } else {
                        ForEach(nearby.peers) { peer in
                            ShellStatRow(label: peer.name, value: "在线")
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                    }
                }
            }

            if let received = nearby.lastReceived {
                ShellSectionTitle(text: "最近收到")
                ShellCard {
                    Text(received).font(.system(size: 12))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            ShellNote(icon: "info.circle", text: "完整的 Apple Handoff / 通用剪贴板依赖 iCloud 与私有框架，公开 API 无法实现。这里提供的是 NotchIsle 设备间基于 Bonjour 的真实局域网接力。")
        }
        .onAppear { if nearbyEnabled { try? nearby.start() } }
    }
}

// MARK: - 4. 镜子

struct LiveMirrorContent: View {
    @ObservedObject private var mirror = MirrorService.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            ShellPageHeader(
                title: "镜子",
                subtitle: "前置摄像头实时预览，画面只在本机显示，不上传、不录制。"
            )

            ShellCard(padding: 0) {
                VStack(spacing: 0) {
                    ShellRow(title: "摄像头状态", desc: mirror.statusText) {
                        switch mirror.authorization {
                        case .authorized:
                            Text(mirror.isRunning ? "预览中" : "就绪")
                                .font(.system(size: 12))
                                .foregroundStyle(mirror.isRunning ? .green : Color.shellTextSecondary)
                        case .notDetermined:
                            Button("授权") { mirror.requestAccess() }.controlSize(.small)
                        default:
                            Button("去设置") { NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Camera")!) }
                                .controlSize(.small)
                        }
                    }
                    HStack(spacing: 8) {
                        if mirror.authorization == .authorized {
                            Button(mirror.isRunning ? "关闭预览" : "开启预览") { mirror.toggle() }
                                .controlSize(.small)
                            Button("拍照") { mirror.capturePhoto() }
                                .controlSize(.small)
                                .disabled(!mirror.isRunning)
                        }
                        if mirror.photoCount > 0 {
                            Text("已拍 \(mirror.photoCount) 张 → 下载目录")
                                .font(.system(size: 11)).foregroundStyle(Color.shellTextSecondary)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 12)
                }
            }

            if mirror.isRunning {
                MirrorPreview(session: mirror.session)
                    .frame(height: 300)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .strokeBorder(Color.shellBorder, lineWidth: 1)
                    )
            } else {
                ShellCard {
                    HStack(spacing: 10) {
                        Image(systemName: "camera.fill").font(.system(size: 22))
                            .foregroundStyle(Color.shellTextTertiary)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("预览未开启").font(.system(size: 13, weight: .medium))
                            Text(mirror.lastError ?? "授权后点击「开启预览」即可看到画面。")
                                .font(.system(size: 11.5)).foregroundStyle(Color.shellTextSecondary)
                        }
                    }
                    .frame(height: 90)
                }
            }

            ShellNote(icon: "lock.shield", text: "使用 AVFoundation 公开接口；拍照保存到下载文件夹。权限被拒绝时不会显示任何伪造画面。")
        }
        .onDisappear { mirror.stopCapture() }
    }
}

/// AVCaptureVideoPreviewLayer 的 NSView 包装。
private struct MirrorPreview: NSViewRepresentable {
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

    func updateNSView(_ nsView: NSView, context: Context) {
        nsView.layer?.sublayers?.first?.frame = nsView.bounds
    }
}

// MARK: - 5. Fractal Windows

struct LiveWindowOverviewContent: View {
    @ObservedObject private var windows = WindowOverviewService.shared
    @State private var minSize: Int = 180

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            ShellPageHeader(
                title: "Fractal Windows",
                subtitle: "用公开 CoreGraphics 接口列出当前所有窗口，点击可切到对应 App。"
            )

            ShellCard(padding: 0) {
                VStack(spacing: 0) {
                    ShellStepperRow(title: "最小窗口边长", desc: "小于此尺寸的窗口（菜单栏图标等）不计入。",
                                    value: $minSize, range: 80...400, unit: "pt")
                        .onChange(of: minSize) { _, newValue in
                            windows.minSize = newValue
                            windows.refresh()
                        }
                    ShellRow(title: "实时刷新", desc: "最近刷新：\(windows.lastRefresh.formatted(date: .omitted, time: .standard))") {
                        Button("刷新") { windows.refresh() }.controlSize(.small)
                    }
                }
                .padding(.horizontal, 16)
            }

            ShellCard(padding: 0) {
                VStack(spacing: 0) {
                    ShellStatRow(label: "可见窗口", value: "\(windows.totalCount)")
                    ShellStatRow(label: "所属 App 数", value: "\(windows.appCount)")
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }

            ShellSectionTitle(text: "窗口列表（\(windows.totalCount)）")
            ShellCard(padding: 0) {
                VStack(spacing: 0) {
                    if windows.windows.isEmpty {
                        HStack(spacing: 8) {
                            Image(systemName: "square.split.diagonal.2x2")
                                .foregroundStyle(Color.shellTextTertiary)
                            Text("点击「刷新」读取当前窗口。")
                                .font(.system(size: 12)).foregroundStyle(Color.shellTextSecondary)
                        }
                        .padding(.horizontal, 16).padding(.vertical, 12)
                    } else {
                        ForEach(windows.windows.prefix(30)) { item in
                            Button { windows.activate(item) } label: {
                                HStack(spacing: 8) {
                                    Image(systemName: "macwindow").font(.system(size: 12))
                                        .foregroundStyle(Color.shellAccent)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(item.title.isEmpty ? item.owner : item.title)
                                            .font(.system(size: 12)).lineLimit(1)
                                        Text("\(item.owner) · \(item.sizeLabel)")
                                            .font(.system(size: 10.5)).foregroundStyle(Color.shellTextTertiary)
                                    }
                                    Spacer(minLength: 8)
                                    Image(systemName: "arrow.right.circle")
                                        .foregroundStyle(Color.shellTextTertiary)
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .padding(.horizontal, 16).padding(.vertical, 7)
                            Divider().foregroundStyle(Color.shellBorder)
                        }
                    }
                }
                .padding(.vertical, 4)
            }

            ShellNote(text: "这是 Sapphire「窗口收纳」实验功能的公开 API 等价实现：真实窗口总览 + 一键切换，不使用私有平铺引擎。")
        }
        .onAppear {
            minSize = windows.minSize
            windows.refresh()
        }
    }
}

// MARK: - 6. 应用锁

struct LiveAppLockContent: View {
    @AppStorage(DefaultsKey.featureEnabledKey("faceID")) private var faceLockEnabled = false
    @ObservedObject private var face = FaceIDService.shared
    @State private var hasProfile = false
    @State private var statusMessage: String?

    private var store: FaceIDStore { FaceIDStore() }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            ShellPageHeader(
                title: "应用锁",
                subtitle: "用摄像头做面容核验，锁住面板入口；逐 App 加锁需私有接口，见下方说明。"
            )

            ShellCard(padding: 0) {
                VStack(spacing: 0) {
                    ShellToggleRow(
                        title: "面板面容锁",
                        desc: faceLockEnabled
                            ? "打开面板时需通过面容核验（有短暂宽限避免重复验证）。"
                            : "开启后，打开面板前需要面容核验。",
                        isOn: $faceLockEnabled
                    )
                    ShellRow(title: "面容档案", desc: hasProfile
                        ? "已录入面容，核验在本机完成。" : "尚未录入，请先录入后再开启面板锁。") {
                        if hasProfile {
                            Text("已录入").font(.system(size: 12)).foregroundStyle(.green)
                        } else {
                            Text("未录入").font(.system(size: 12)).foregroundStyle(Color.shellTextSecondary)
                        }
                    }
                    HStack(spacing: 8) {
                        Button(hasProfile ? "重新录入" : "录入面容") { enroll() }
                            .controlSize(.small)
                        Button("验证一次") { verify() }
                            .controlSize(.small)
                            .disabled(!hasProfile)
                        if hasProfile {
                            Button("删除档案") {
                                face.eraseProfile()
                                refreshProfile()
                            }
                            .controlSize(.small)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 12)
                }
            }

            if let message = statusMessage ?? face.statusText {
                ShellNote(icon: "faceid", text: message)
            }

            ShellNote(icon: "info.circle", text: "逐个 App 加锁需要拦截他人 App 的启动，macOS 无公开 API。这里提供的是等价的「面板入口面容锁」：录入与核验全部用 Vision 框架在本机完成，不上传人脸数据。")
        }
        .onAppear { refreshProfile() }
    }

    private func refreshProfile() {
        let s = store
        s.load()
        hasProfile = s.hasProfile
    }

    private func enroll() {
        face.presentEnrollment(onDone: { refreshProfile(); statusMessage = "录入成功。" },
                               onError: { statusMessage = $0 })
    }

    private func verify() {
        face.presentVerification(onSuccess: { statusMessage = "验证通过。" },
                                 onFailure: { statusMessage = $0 })
    }
}
