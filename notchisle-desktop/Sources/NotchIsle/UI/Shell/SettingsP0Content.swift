// SettingsP0Content.swift — 补齐 5 个「功能已实现、设置页为空」的页面。
//
// 覆盖：认证 / 附近共享 / 锁屏 / 音频 / 蓝牙。
// 所有视图只读或调用已注册服务的公开接口，不堆假开关、不另建服务实例。

import AppKit
import CoreAudio
import SwiftUI

/// 把设置页开关直接接到 FeatureRuntime，保证权限门槛、服务生命周期与菜单状态一致。
private func shellRuntimeBinding(_ feature: AppFeature) -> Binding<Bool> {
    Binding(
        get: { FeatureRuntime.shared.isActive(feature) },
        set: { _ in FeatureRuntime.shared.toggle(feature) }
    )
}

private func shellPermissionLabel(_ status: PermissionStatus) -> String {
    switch status {
    case .granted: return "已授权"
    case .denied: return "未授权"
    case .notRequested: return "未请求"
    case .checking: return "检查中"
    case .unavailable: return "不可用"
    }
}

// MARK: - 1. 认证（系统权限 + 面容核验状态）

struct LiveAuthContent: View {
    @ObservedObject private var permissions = Permissions.shared
    @ObservedObject private var face = FaceIDService.shared
    @ObservedObject private var runtime = FeatureRuntime.shared
    @State private var hasProfile = false
    @State private var message: String?

    private let items: [(String, String, PermissionType)] = [
        ("辅助功能", "窗口管理、窗口分区与击键相关功能", .accessibility),
        ("屏幕录制", "一圈即搜需要截取屏幕选区", .screenRecording),
        ("完全磁盘访问", "下载监控与文件操作进度读取受保护目录", .fullDiskAccess),
        ("通知", "计时结束、专注时段与提醒卡片", .notifications),
        ("相机", "面容核验与镜子预览", .camera),
        ("麦克风", "Gemini Live 语音对话", .microphone),
    ]

    private var store: FaceIDStore { FaceIDStore() }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            ShellPageHeader(
                title: "认证",
                subtitle: "查看系统授权状态与本机面容核验配置；所有判断均来自公开 API。"
            )

            ShellSectionTitle(text: "系统权限")
            ShellCard(padding: 0) {
                VStack(spacing: 0) {
                    ForEach(items, id: \.2) { title, desc, type in
                        let status = status(for: type)
                        ShellRow(title: title, desc: desc) {
                            HStack(spacing: 8) {
                                Text(shellPermissionLabel(status))
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(status == .granted ? .green : Color.shellTextSecondary)
                                if status != .granted {
                                    Button("请求授权") { permissions.request(type) }
                                        .controlSize(.small)
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, 16)
            }

            ShellSectionTitle(text: "面容核验")
            ShellCard(padding: 0) {
                VStack(spacing: 0) {
                    ShellToggleRow(
                        title: "启用面板面容锁",
                        desc: runtime.isActive(.faceID)
                            ? "打开面板前核验面容，60 秒内重复打开免验证。"
                            : "开启后，录入面容即可为面板入口加一道本机核验。",
                        isOn: shellRuntimeBinding(.faceID)
                    )
                    ShellStatRow(label: "面容档案", value: hasProfile ? "已录入" : "未录入")
                    ShellStatRow(label: "上次通过", value: lastVerifiedText)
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
                                message = "面容档案已删除。"
                            }
                            .controlSize(.small)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 12)
                }
            }

            if let message = message ?? face.statusText {
                ShellNote(icon: "faceid", text: message)
            }

            ShellNote(icon: "lock.shield", text: "面容录入与比对用 Vision 在本机完成，不上传人脸数据；逐 App 加锁的完整配置见「应用锁」。")
        }
        .onAppear { refreshProfile() }
    }

    private func status(for type: PermissionType) -> PermissionStatus {
        switch type {
        case .accessibility: return permissions.accessibility
        case .screenRecording: return permissions.screenRecording
        case .fullDiskAccess: return permissions.fullDiskAccess
        case .notifications: return permissions.notifications
        case .camera: return permissions.camera
        case .microphone: return permissions.microphone
        case .none: return .granted
        }
    }

    private var lastVerifiedText: String {
        guard let date = FaceIDService.lastVerifiedAt else { return "尚未验证" }
        return date.formatted(date: .omitted, time: .shortened)
    }

    private func refreshProfile() {
        let s = store
        s.load()
        hasProfile = s.hasProfile
    }

    private func enroll() {
        face.presentEnrollment(onDone: { refreshProfile(); message = "录入成功。" },
                               onError: { message = $0 })
    }

    private func verify() {
        face.presentVerification(onSuccess: { message = "验证通过。" },
                                 onFailure: { message = $0 })
    }
}

// MARK: - 2. 附近共享（端到端加密局域网接力）

struct LiveNearbyShareContent: View {
    @ObservedObject private var nearby = NearbyShareService.shared
    @ObservedObject private var runtime = FeatureRuntime.shared
    @State private var shareText = ""
    @State private var selectedPeerID = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            ShellPageHeader(
                title: "附近共享",
                subtitle: "同一局域网的 NotchIsle 设备之间，通过 Bonjour 发现并加密接力文本。"
            )

            ShellCard(padding: 0) {
                VStack(spacing: 0) {
                    ShellToggleRow(
                        title: "启用附近共享",
                        desc: runtime.isActive(.nearbyShare)
                            ? "正在广播本机并扫描附近的 NotchIsle 设备。"
                            : "开启后在本机局域网广播 _notchisle-share._tcp. 服务。",
                        isOn: shellRuntimeBinding(.nearbyShare)
                    )
                    ShellStatRow(label: "本机名称", value: nearby.ownName)
                    ShellStatRow(label: "传输协议", value: "ECDH P-256 → HKDF → AES-GCM")
                    ShellStatRow(label: "当前载荷", value: "文本（v1 不支持文件）")
                }
                .padding(.horizontal, 16)
            }

            if let prompt = nearby.prompt {
                ShellSectionTitle(text: "待确认的传输")
                ShellCard {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("来自 \(prompt.peerName)").font(.system(size: 13, weight: .semibold))
                        Text(prompt.preview).font(.system(size: 12))
                            .foregroundStyle(Color.shellTextSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                        HStack(spacing: 8) {
                            Button("接受") { nearby.acceptPrompt() }.controlSize(.small)
                            Button("拒绝") { nearby.rejectPrompt() }.controlSize(.small)
                        }
                    }
                }
            }

            ShellSectionTitle(text: "附近设备（\(nearby.peers.count)）")
            ShellCard(padding: 0) {
                VStack(spacing: 0) {
                    if nearby.peers.isEmpty {
                        HStack(spacing: 8) {
                            Image(systemName: "antenna.radiowaves.left.and.right")
                                .foregroundStyle(Color.shellTextTertiary)
                            Text(runtime.isActive(.nearbyShare)
                                 ? "正在扫描局域网…"
                                 : "开启附近共享后开始扫描。")
                                .font(.system(size: 12)).foregroundStyle(Color.shellTextSecondary)
                        }
                        .padding(.horizontal, 16).padding(.vertical, 12)
                    } else {
                        ForEach(nearby.peers) { peer in
                            ShellStatRow(label: peer.name, value: "已连接")
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                    }
                }
            }

            if !nearby.peers.isEmpty {
                ShellSectionTitle(text: "发送文本")
                ShellCard(padding: 0) {
                    VStack(spacing: 8) {
                        Picker("目标设备", selection: targetBinding) {
                            ForEach(nearby.peers) { Text($0.name).tag($0.id) }
                        }
                        .labelsHidden()
                        .frame(maxWidth: .infinity, alignment: .leading)
                        HStack(spacing: 8) {
                            TextField("要发送的文本…", text: $shareText)
                                .textFieldStyle(.roundedBorder)
                                .font(.system(size: 12))
                            Button("发送") {
                                nearby.sendText(shareText, to: target)
                                shareText = ""
                            }
                            .controlSize(.small)
                            .disabled(shareText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                }
            }

            if let received = nearby.lastReceived {
                ShellSectionTitle(text: "最近收到（已写入剪贴板）")
                ShellCard {
                    Text(received).font(.system(size: 12))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            if let error = nearby.lastError {
                ShellNote(icon: "exclamationmark.triangle", text: "最近错误：\(error)")
            }

            ShellNote(icon: "info.circle", text: "这是 NotchIsle 自家族协议，与 Google Quick Share / Apple AirDrop 不互通；接收内容会自动复制到本机剪贴板，注意只接受可信设备。")
        }
    }

    private var target: String {
        if nearby.peers.contains(where: { $0.id == selectedPeerID }) { return selectedPeerID }
        return nearby.peers.first?.id ?? ""
    }

    private var targetBinding: Binding<String> {
        Binding(get: { target }, set: { selectedPeerID = $0 })
    }
}

// MARK: - 3. 锁屏（系统锁屏时的公开 API 覆盖层）

struct LiveLockScreenContent: View {
    @ObservedObject private var widgets = LockScreenWidgetsService.shared
    @ObservedObject private var runtime = FeatureRuntime.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            ShellPageHeader(
                title: "锁屏",
                subtitle: "锁屏时显示时钟与实时系统指标；使用系统锁屏/解锁通知驱动。"
            )

            ShellCard(padding: 0) {
                VStack(spacing: 0) {
                    ShellToggleRow(
                        title: "锁屏小组件",
                        desc: runtime.isActive(.lockScreenWidgets)
                            ? "已监听 com.apple.screenIsLocked / Unlocked 通知。"
                            : "开启后，锁屏时升起一层半透明指标浮层。",
                        isOn: shellRuntimeBinding(.lockScreenWidgets)
                    )
                    ShellStatRow(label: "覆盖层状态",
                                 value: widgets.isLockedVisible ? "显示中（已锁定）" : "待机（未锁定）")
                }
                .padding(.horizontal, 16)
            }

            if let s = widgets.snapshot {
                ShellSectionTitle(text: "最近一次采样")
                ShellCard(padding: 0) {
                    VStack(spacing: 0) {
                        ShellStatRow(label: "CPU", value: "\(s.cpu)%")
                        ShellStatRow(label: "内存压力", value: "\(s.memory)%")
                        ShellStatRow(label: "网络吞吐", value: "\(s.networkKBps) KB/s")
                        if s.battery >= 0 {
                            ShellStatRow(label: "电池",
                                         value: "\(s.battery)%\(s.charging ? " · 充电中" : "")")
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                }
            }

            ShellNote(icon: "info.circle", text: "对应 Sapphire 锁屏挂件的公开 API 子集：系统通知触发、CGShieldingWindowLevel()+1 半透明浮层、忽略鼠标事件。不注入 SkyLight 私有空间，最坏情况只是桌面上出现指标卡片，不会黑屏。")
        }
    }
}

// MARK: - 4. 音频（系统音量 / 输入设备 / 逐 App 静音 / 系统提示音）

struct LiveAudioContent: View {
    @ObservedObject private var runtime = FeatureRuntime.shared
    @ObservedObject private var sounds = SystemSoundsService.shared
    @State private var volume: Double = 0.5
    @State private var isMuted = false
    @State private var inputDevices: [SoundMixerService.InputDevice] = []
    @State private var selectedInputID: AudioObjectID = 0

    private var mixer: SoundMixerService? {
        runtime.service(for: .audioToggle) as? SoundMixerService
    }
    private var deviceMixer: SoundMixerService? {
        runtime.service(for: .inputDeviceSelect) as? SoundMixerService
    }
    private var perApp: PerAppAudioService? { PerAppAudioService.shared }

    private let columns = [GridItem(.adaptive(minimum: 92), spacing: 8)]

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            ShellPageHeader(
                title: "音频",
                subtitle: "系统输出音量、默认输入设备、逐 App 静音与系统提示音，均基于 Core Audio / NSSound 公开接口。"
            )

            ShellSectionTitle(text: "系统输出")
            ShellCard(padding: 0) {
                VStack(spacing: 0) {
                    ShellRow(title: "主音量", desc: isMuted ? "当前处于静音状态。" : "直接写入默认输出设备的 Core Audio 音量。") {
                        HStack(spacing: 10) {
                            Slider(value: $volume, in: 0...1, step: 0.05)
                                .frame(width: 190)
                                .onChange(of: volume) { _, newValue in
                                    mixer?.setVolume(CGFloat(newValue))
                                }
                            Text("\(Int(volume * 100))%")
                                .font(.system(size: 11.5).monospacedDigit())
                                .foregroundStyle(Color.shellTextSecondary)
                                .frame(width: 38, alignment: .trailing)
                            Button(isMuted ? "取消静音" : "静音") {
                                mixer?.toggleMute()
                                syncMixer()
                            }
                            .controlSize(.small)
                        }
                    }
                    ShellRow(title: "默认输入设备", desc: "枚举本机麦克风与音频输入，切换立即生效。") {
                        if inputDevices.isEmpty {
                            Text("未找到输入设备").font(.system(size: 11.5))
                                .foregroundStyle(Color.shellTextSecondary)
                        } else {
                            Picker("", selection: $selectedInputID) {
                                ForEach(inputDevices) { Text($0.name).tag($0.id) }
                            }
                            .labelsHidden()
                            .frame(width: 230)
                            .onChange(of: selectedInputID) { _, newID in
                                _ = deviceMixer?.selectInputDevice(newID)
                            }
                        }
                    }
                }
                .padding(.horizontal, 16)
            }

            ShellSectionTitle(text: "逐 App 音频")
            ShellCard(padding: 0) {
                VStack(spacing: 0) {
                    ShellToggleRow(
                        title: "逐 App 音频控制",
                        desc: runtime.isActive(.volumeMixer)
                            ? "正在轮询当前发声进程，点击可创建/销毁静音 tap。"
                            : "开启后列出正在发声的应用，并支持单应用静音。",
                        isOn: shellRuntimeBinding(.volumeMixer)
                    )
                    if runtime.isActive(.volumeMixer) {
                        if let apps = perApp?.apps, !apps.isEmpty {
                            ForEach(apps) { app in
                                let muted = perApp?.isMuted(app.pid) ?? false
                                ShellRow(title: app.name,
                                         desc: muted ? "已静音（点击恢复）" : "正在输出音频",
                                         showDivider: app.id != apps.last?.id) {
                                    Button(muted ? "取消静音" : "静音") {
                                        perApp?.toggleMute(app)
                                    }
                                    .controlSize(.small)
                                }
                                .padding(.horizontal, 16)
                            }
                        } else {
                            Text("当前没有正在发声的应用。")
                                .font(.system(size: 12)).foregroundStyle(Color.shellTextSecondary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, 16).padding(.vertical, 10)
                        }
                    }
                }
            }

            ShellSectionTitle(text: "系统提示音")
            ShellCard(padding: 0) {
                VStack(alignment: .leading, spacing: 10) {
                    ShellToggleRow(
                        title: "提示音试听",
                        desc: sounds.lastPlayed.map { "最近播放：\($0)" }
                            ?? "macOS 内置固定提示音集合，点击试听。",
                        isOn: shellRuntimeBinding(.systemSounds)
                    )
                    if runtime.isActive(.systemSounds) {
                        LazyVGrid(columns: columns, spacing: 8) {
                            ForEach(SystemSoundsService.soundNames, id: \.self) { name in
                                Button(name) { sounds.play(name) }
                                .controlSize(.small)
                                .buttonStyle(.bordered)
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.bottom, 12)
                    }
                    HStack(spacing: 8) {
                        Button("打开系统声音设置") { SettingsPane.sound.open() }
                            .controlSize(.small)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 12)
                }
            }

            ShellNote(icon: "info.circle", text: "逐 App 连续音量滑块需要聚合设备 + 私有多 tap 混音顺序，可能影响系统声音，因此这里只提供安全可逆的单 App 静音；通知音由 macOS 系统偏好决定，不伪造应用内开关。")
        }
        .onAppear { syncMixer() }
    }

    private func syncMixer() {
        if let mixer {
            volume = Double(mixer.volume)
            isMuted = mixer.isMuted
        }
        if let deviceMixer {
            inputDevices = deviceMixer.inputDevices()
            selectedInputID = deviceMixer.currentInputDeviceID()
        }
    }
}

// MARK: - 5. 蓝牙（附近广播设备雷达）

struct LiveBluetoothContent: View {
    @ObservedObject private var radar = BluetoothRadarService.shared
    @ObservedObject private var runtime = FeatureRuntime.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            ShellPageHeader(
                title: "蓝牙",
                subtitle: "通过 CoreBluetooth 扫描附近正在广播的设备与信号强度。"
            )

            ShellCard(padding: 0) {
                VStack(spacing: 0) {
                    ShellToggleRow(
                        title: "蓝牙雷达",
                        desc: runtime.isActive(.bluetoothRadar)
                            ? "持续扫描附近广播设备；首次开启会触发系统蓝牙权限。"
                            : "开启后扫描附近广播的蓝牙设备并显示 RSSI。",
                        isOn: shellRuntimeBinding(.bluetoothRadar)
                    )
                    ShellRow(title: "适配器状态",
                             desc: radar.radioOn == true ? "蓝牙已开启，正在扫描。" : "等待蓝牙状态回调。") {
                        Button("重新扫描") { radar.rescan() }
                            .controlSize(.small)
                            .disabled(!runtime.isActive(.bluetoothRadar))
                    }
                }
                .padding(.horizontal, 16)
            }

            ShellSectionTitle(text: "附近广播设备（\(radar.entries.count)）")
            ShellCard(padding: 0) {
                VStack(spacing: 0) {
                    if radar.entries.isEmpty {
                        HStack(spacing: 8) {
                            Image(systemName: "bluetooth")
                                .foregroundStyle(Color.shellTextTertiary)
                            Text(runtime.isActive(.bluetoothRadar)
                                 ? (radar.radioOn == false ? "蓝牙未开启，请先在系统设置中打开。" : "正在扫描…")
                                 : "开启蓝牙雷达后开始扫描。")
                                .font(.system(size: 12)).foregroundStyle(Color.shellTextSecondary)
                        }
                        .padding(.horizontal, 16).padding(.vertical, 12)
                    } else {
                        ForEach(radar.entries) { entry in
                            ShellStatRow(label: entry.name, value: "\(entry.rssi) dBm")
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                    }
                }
            }

            ShellNote(icon: "info.circle", text: "macOS 27 起 IOBluetooth 已移除已连接设备枚举的 C API，因此「列出已配对/已连接设备」没有公开实现。这里显示的是 CoreBluetooth 真实扫描到的广播设备，最多保留信号最强的 12 台。")
        }
    }
}
