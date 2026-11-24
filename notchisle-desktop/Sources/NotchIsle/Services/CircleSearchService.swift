// CircleSearchService.swift — 一圈即搜（Circle to Search）
//
// 流程：全局热键（默认 ⌥⇧S，可配置）→ 全屏无边框透明遮罩窗拖拽圈选 →
//       截取选区图像 → 多模态 LLM 识别 → 结果浮窗（可复制、可重问）。
//
// 工程要点：
//   * HotKeyParser 为纯函数（字符串 ↔ Carbon 键码），单测锁定往返语义。
//   * 截图优先 ScreenCaptureKit（macOS 14+ SCScreenshotManager），回退
//     CGDisplayCreateImage（deprecated 警告可接受）。屏幕录制权限走项目
//     已有 TCC 反应式模式：无权限时引导用户开权限，绝不崩溃。
//   * 服务是状态型开关：toggle = 注册/注销热键。

import AppKit
import Carbon.HIToolbox
import Foundation
import ScreenCaptureKit

// MARK: - 热键解析（纯函数）

/// 热键描述：修饰键位掩码（Carbon 语义）+ 主键码
public struct HotKeySpec: Equatable, Sendable {
    public var carbonFlags: UInt32
    public var keyCode: UInt32

    public init(carbonFlags: UInt32, keyCode: UInt32) {
        self.carbonFlags = carbonFlags
        self.keyCode = keyCode
    }

    /// Carbon 修饰键掩码（来自 Events.h）
    public static let cmdFlag: UInt32 = 1 << 8        // 256
    public static let shiftFlag: UInt32 = 1 << 9      // 512
    public static let optionFlag: UInt32 = 1 << 11    // 2048
    public static let controlFlag: UInt32 = 1 << 12   // 4096
}

/// 热键字符串解析/序列化："option+shift+s" ↔ HotKeySpec。
/// 纯函数、无 Carbon 副作用，供持久化与设置 UI 复用。
public enum HotKeyParser {

    /// 字母/数字键的 ANSI 键码表（kVK_ANSI_*）
    public static let letterKeyCodes: [Character: UInt32] = [
        "a": 0, "s": 1, "d": 2, "f": 3, "h": 4, "g": 5, "z": 6, "x": 7, "c": 8, "v": 9,
        "b": 11, "q": 12, "w": 13, "e": 14, "r": 15, "y": 16, "t": 17,
        "u": 20, "i": 22, "o": 23, "p": 25, "l": 37, "j": 38, "k": 40, "n": 45, "m": 46
    ]
    public static let digitKeyCodes: [Character: UInt32] = [
        "0": 29, "1": 18, "2": 19, "3": 20, "4": 21,
        "5": 23, "6": 22, "7": 26, "8": 28, "9": 25
    ]

    /// 默认热键 ⌥⇧S（任务约定）
    public static let defaultSpec = HotKeySpec(
        carbonFlags: HotKeySpec.optionFlag | HotKeySpec.shiftFlag,
        keyCode: letterKeyCodes["s"]!
    )
    /// 默认配置串
    public static let defaultString = "option+shift+s"

    /// 解析 "option+shift+s" / "cmd+ctrl+k" 等；大小写不敏感；无效返回 nil。
    public static func parse(_ raw: String) -> HotKeySpec? {
        let parts = raw.lowercased()
            .split(separator: "+")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        guard parts.count >= 2 else { return nil }

        var flags: UInt32 = 0
        var keyCode: UInt32?
        for part in parts {
            switch part {
            case "option", "alt": flags |= HotKeySpec.optionFlag
            case "shift": flags |= HotKeySpec.shiftFlag
            case "control", "ctrl": flags |= HotKeySpec.controlFlag
            case "command", "cmd": flags |= HotKeySpec.cmdFlag
            default:
                // 最后一段必须是单字符主键
                guard let ch = part.first, part.count == 1 else { return nil }
                let code = letterKeyCodes[ch] ?? digitKeyCodes[ch]
                guard let code else { return nil }
                keyCode = code
            }
        }
        guard let keyCode else { return nil }
        return HotKeySpec(carbonFlags: flags, keyCode: keyCode)
    }

    /// 序列化回规范串（修饰词固定顺序 control+option+shift+cmd+key）
    public static func serialize(_ spec: HotKeySpec) -> String {
        var parts: [String] = []
        if spec.carbonFlags & HotKeySpec.controlFlag != 0 { parts.append("control") }
        if spec.carbonFlags & HotKeySpec.optionFlag != 0 { parts.append("option") }
        if spec.carbonFlags & HotKeySpec.shiftFlag != 0 { parts.append("shift") }
        if spec.carbonFlags & HotKeySpec.cmdFlag != 0 { parts.append("cmd") }
        if let ch = keyCodeCharacter(spec.keyCode) { parts.append(String(ch)) }
        return parts.joined(separator: "+")
    }

    /// 键码 → 字符（往返验证用；覆盖字母与数字表）
    public static func keyCodeCharacter(_ code: UInt32) -> Character? {
        if let pair = letterKeyCodes.first(where: { $0.value == code }) { return pair.key }
        if let pair = digitKeyCodes.first(where: { $0.value == code }) { return pair.key }
        return nil
    }

    /// 从 UserDefaults 读取当前热键（缺省 ⌥⇧S）；非法存储值回落默认。
    public static func load(from defaults: UserDefaults = .standard) -> HotKeySpec {
        guard let raw = defaults.string(forKey: DefaultsKey.circleSearchHotkey.rawValue),
              let spec = parse(raw)
        else { return defaultSpec }
        return spec
    }

    /// 持久化热键
    public static func save(_ spec: HotKeySpec, to defaults: UserDefaults = .standard) {
        defaults.set(serialize(spec), forKey: DefaultsKey.circleSearchHotkey.rawValue)
    }
}

// MARK: - 屏幕截图管理

public enum ScreenCaptureError: Error, Equatable {
    case permissionDenied
    case captureFailed
    case noDisplay
}

/// 选区截图。ScreenCaptureKit 优先（macOS 14+），CG API 回退。
public enum ScreenCaptureManager {

    /// 屏幕录制权限预检（TCC 反应式模式：只查询不弹窗）
    public static func hasPermission() -> Bool {
        CGPreflightScreenCaptureAccess()
    }

    /// 请求权限：打开系统设置对应面板（复用项目 Permissions 通道）
    public static func requestPermission() {
        Permissions.shared.request(.screenRecording)
    }

    /// 截取指定屏幕上的矩形（坐标为屏幕点坐标，屏幕局部）。
    /// 无权限 → 抛 permissionDenied（由上层引导用户授权，不崩溃）。
    public static func captureImage(screen: NSScreen, rect: NSRect) async throws -> CGImage {
        guard hasPermission() else {
            requestPermission()
            throw ScreenCaptureError.permissionDenied
        }
        // 先试 ScreenCaptureKit（macOS 14+）
        if #available(macOS 14.0, *), let image = try? await captureWithSCK(screen: screen, rect: rect) {
            return image
        }
        // 回退 CG Display API
        return try captureWithCG(screen: screen, rect: rect)
    }

    /// ScreenCaptureKit 路径：display 过滤器 + SCScreenshotManager
    @available(macOS 14.0, *)
    static func captureWithSCK(screen: NSScreen, rect: NSRect) async throws -> CGImage {
        let displayID = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID
        guard let displayID else { throw ScreenCaptureError.noDisplay }

        // 同步桥接：SCShareableContent 查询 + 截图
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        guard let display = content.displays.first(where: { $0.displayID == displayID }) else {
            throw ScreenCaptureError.noDisplay
        }
        let filter = SCContentFilter(display: display, excludingWindows: [])
        let configuration = SCStreamConfiguration()
        // 点坐标 → 像素坐标（Retina 缩放）
        let scale = screen.backingScaleFactor
        configuration.width = Int(rect.width * scale)
        configuration.height = Int(rect.height * scale)
        configuration.sourceRect = rect
        configuration.showsCursor = false
        configuration.captureResolution = .best

        let sampleBuffer = try await SCScreenshotManager.captureSampleBuffer(
            contentFilter: filter, configuration: configuration)
        guard let imageBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else {
            throw ScreenCaptureError.captureFailed
        }
        let ciImage = CIImage(cvImageBuffer: imageBuffer)
        let context = CIContext()
        guard let cgImage = context.createCGImage(ciImage, from: ciImage.extent) else {
            throw ScreenCaptureError.captureFailed
        }
        return cgImage
    }

    /// CG 回退路径（macOS 14 环境基本不会走到；deprecated 警告可接受）
    static func captureWithCG(screen: NSScreen, rect: NSRect) throws -> CGImage {
        let displayID = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID
        guard let displayID else { throw ScreenCaptureError.noDisplay }
        let scale = screen.backingScaleFactor
        // CG 坐标系 y 翻转：屏幕局部点坐标 → 全局像素坐标
        let screenHeight = screen.frame.height
        let px = Int(rect.origin.x * scale)
        let py = Int((screenHeight - rect.origin.y - rect.height) * scale)
        let pw = Int(rect.width * scale)
        let ph = Int(rect.height * scale)
        guard let image = CGDisplayCreateImage(
            displayID,
            rect: CGRect(x: px, y: py, width: pw, height: ph)
        ) else {
            throw ScreenCaptureError.captureFailed
        }
        return image
    }
}

// MARK: - 圈选流程协调器

/// 一圈即搜流程状态机：idle → selecting → recognizing → result / failed
@MainActor
public final class CircleSearchCoordinator: ObservableObject {

    public enum Phase: Equatable {
        case idle
        case selecting                    // 遮罩窗已弹出，等待圈选
        case recognizing                  // 识别中
        case result(text: String)         // 识别完成
        case failed(message: String)      // 失败（权限/网络/双源皆败）
    }

    @Published public private(set) var phase: Phase = .idle
    /// 重问历史（展开面板用）
    @Published public private(set) var lastQuestion: String = ""
    /// 最近一次圈选的压缩图（重问复用；不落盘、不进日志）
    public private(set) var lastImageJPEG: Data?

    private let recognizer: VisionRecognizing
    private var overlayController: SelectionOverlayController?

    public nonisolated init(recognizer: VisionRecognizing = VisionCoordinator()) {
        self.recognizer = recognizer
    }

    /// 开始圈选（热键触发入口）
    public func beginSelection() {
        guard phase != .selecting else { return }
        overlayController = SelectionOverlayController { [weak self] image, screenRect in
            self?.handleSelection(image: image, screenRect: screenRect)
        } onCancel: { [weak self] in
            self?.phase = .idle
        }
        overlayController?.begin()
        phase = .selecting
    }

    /// 取消圈选（Esc）
    public func cancelSelection() {
        overlayController?.end()
        overlayController = nil
        phase = .idle
    }

    /// 圈选完成 → 压缩 → 识别 → 结果浮窗
    func handleSelection(image: CGImage, screenRect: NSRect) {
        overlayController?.end()
        overlayController = nil
        phase = .recognizing
        Task {
            do {
                // JPEG 分级压缩 ≤1.5MB（任务约定）
                guard let jpeg = ImageCompressor.jpegData(from: image, maxBytes: 1_500_000) else {
                    await MainActor.run { self.phase = .failed(message: L("circle.compressFailed", "截图压缩失败")) }
                    return
                }
                let prompt = L("circle.defaultPrompt",
                               "请识别并总结这张截图里的内容，用简体中文回答；如有文字请先完整转写。")
                let text = try await recognizer.recognize(imageJPEG: jpeg, prompt: prompt)
                await MainActor.run {
                    self.lastImageJPEG = jpeg
                    self.lastQuestion = ""
                    self.phase = .result(text: text)
                    ResultPanelController.shared.show(text: text, coordinator: self)
                }
            } catch ScreenCaptureError.permissionDenied {
                await MainActor.run { self.phase = .failed(message: L("circle.needPermission", "需要屏幕录制权限")) }
            } catch VisionError.missingAPIKey {
                await MainActor.run { self.phase = .failed(message: L("circle.noKey", "未找到豆包 API Key，且本地识别服务不可用")) }
            } catch {
                await MainActor.run { self.phase = .failed(message: L("circle.unavailable", "识别服务不可用")) }
            }
        }
    }

    /// 结果浮窗里的「重问」入口（复用最近一次圈选的压缩图）
    public func askAgain(question: String) {
        guard let jpeg = lastImageJPEG else { return }
        phase = .recognizing
        lastQuestion = question
        Task {
            do {
                let text = try await recognizer.recognize(imageJPEG: jpeg, prompt: question)
                await MainActor.run {
                    self.phase = .result(text: text)
                    ResultPanelController.shared.update(text: text)
                }
            } catch {
                await MainActor.run {
                    self.phase = .failed(message: L("circle.unavailable", "识别服务不可用"))
                }
            }
        }
    }
}

// VisionError 扩展：权限类错误（截图层抛出的 permissionDenied 在协调器里单独映射）
extension VisionError {
    static let permissionDeniedFallback = VisionError.network("permission denied")
}

// MARK: - 服务（BaseFeatureService 模式注册）

/// 状态型开关服务：toggle = 注册/注销全局热键。
public final class CircleSearchService: ObservableObject, FeatureService {

    public static var shared = CircleSearchService()

    // FeatureService conformance（toggle 生命周期 → setRunning）
    public var isEnabled: Bool { hotkeyRegistered }
    public func start() throws { setRunning(true) }
    public func stop() throws { setRunning(false) }

    public let feature = AppFeature.circleSearch
    @Published public private(set) var hotkeyRegistered = false

    private var hotKeyRef: EventHotKeyRef?
    private var eventHandler: EventHandlerRef?
    /// 协调器（热键触发入口）
    public let coordinator = CircleSearchCoordinator()

    public init() {}

    /// 幂等启动：注册 Carbon 全局热键
    public func setRunning(_ running: Bool) {
        if running {
            registerHotkey()
        } else {
            unregisterHotkey()
        }
    }

    // MARK: Carbon 热键

    private func registerHotkey() {
        guard hotKeyRef == nil else { return }
        let spec = HotKeyParser.load()
        // 安装一次性 handler（幂等）
        if eventHandler == nil {
            var eventType = EventTypeSpec(eventClass: OSType(kEventClassKeyboard),
                                          eventKind: UInt32(kEventHotKeyPressed))
            let userData = Unmanaged.passRetained(self).toOpaque()
            InstallEventHandler(GetApplicationEventTarget(), { _, event, userData in
                guard let userData else { return noErr }
                let service = Unmanaged<CircleSearchService>.fromOpaque(userData).takeUnretainedValue()
                DispatchQueue.main.async {
                    service.coordinator.beginSelection()
                }
                return noErr
            }, 1, &eventType, userData, &eventHandler)
        }
        var hotKeyID = EventHotKeyID(signature: OSType(0x4E495345) /* "NISE" */, id: 1)
        let status = RegisterEventHotKey(spec.keyCode,
                                         spec.carbonFlags,
                                         hotKeyID,
                                         GetApplicationEventTarget(),
                                         0,
                                         &hotKeyRef)
        _ = hotKeyID
        hotkeyRegistered = (status == noErr)
    }

    private func unregisterHotkey() {
        if let hotKeyRef {
            UnregisterEventHotKey(hotKeyRef)
            self.hotKeyRef = nil
        }
        if let eventHandler {
            RemoveEventHandler(eventHandler)
            self.eventHandler = nil
        }
        hotkeyRegistered = false
    }
}
