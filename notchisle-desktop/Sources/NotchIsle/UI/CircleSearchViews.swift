// CircleSearchViews.swift — 一圈即搜的 UI 层
//
// 两块：
//   1. SelectionOverlayController — 全屏无边框透明遮罩窗（每屏一个），
//      自绘半透明黑底 + 鼠标拖拽圈选路径；Esc 取消；松手截取圈选包围矩形。
//   2. ResultPanelController — 结果浮窗（NSPanel + SwiftUI）：
//      识别文本可复制 + 重问输入框。
//
// 权限语义（TCC 反应式）：遮罩窗始终能弹起；真正截图失败时抛
// permissionDenied，由协调器映射为引导文案，不崩溃。

import AppKit
import SwiftUI

// MARK: - 圈选遮罩窗

/// 每屏一个遮罩窗；completion 在圈选完成（松开鼠标）时回调
/// （截好的 CGImage + 屏幕点坐标矩形），Esc 取消走 onCancel。
public final class SelectionOverlayController {

    private let onComplete: (CGImage, NSRect) -> Void
    private let onCancel: () -> Void
    private var windows: [SelectionOverlayWindow] = []

    public init(onComplete: @escaping (CGImage, NSRect) -> Void,
                onCancel: @escaping () -> Void) {
        self.onComplete = onComplete
        self.onCancel = onCancel
    }

    /// 弹出全部屏幕的遮罩窗
    public func begin() {
        for screen in NSScreen.screens {
            let window = SelectionOverlayWindow(
                screen: screen,
                onComplete: handleCompletion,
                onCancel: onCancel)
            windows.append(window)
            window.makeKeyAndOrderFront(nil)
        }
        // 让首屏窗口接收键盘（Esc）
        windows.first?.makeKey()
    }

    /// 关闭全部遮罩窗
    public func end() {
        for window in windows { window.orderOut(nil) }
        windows.removeAll()
    }

    private func handleCompletion(image: CGImage, rect: NSRect) {
        end()
        onComplete(image, rect)
    }
}

/// 可成为 key window 的无边框窗（Esc 需要键盘事件）
final class SelectionOverlayWindow: NSWindow {

    /// 圈选结果回调（由唯一显示圈选层的窗口回传）
    static var activeCompletion: ((CGImage, NSRect) -> Void)?
    static var activeCancel: (() -> Void)?

    init(screen: NSScreen,
         onComplete: @escaping (CGImage, NSRect) -> Void,
         onCancel: @escaping () -> Void) {
        super.init(contentRect: screen.frame,
                   styleMask: [.borderless],
                   backing: .buffered,
                   defer: false)
        isOpaque = false
        backgroundColor = .clear
        level = .screenSaver
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        ignoresMouseEvents = false
        // 只有"包含全局鼠标起点"的窗口负责圈选与回调
        let isLead = (screen == NSScreen.screens.first)
        contentView = SelectionOverlayView(frame: screen.frame,
                                           isLead: isLead,
                                           screen: screen)
        if isLead {
            Self.activeCompletion = onComplete
            Self.activeCancel = onCancel
        }
    }

    override var canBecomeKey: Bool { true }

    override func keyDown(with event: NSEvent) {
        // Esc 取消
        if event.keyCode == 53 {
            Self.activeCancel?()
        }
    }
}

/// 自绘遮罩层：半透明黑底 + 圈选路径高亮
final class SelectionOverlayView: NSView {

    private let isLead: Bool
    private let screen: NSScreen
    private var dragStart: NSPoint?
    private var dragCurrent: NSPoint?
    private var selectionRect: NSRect? { currentSelectionRect() }

    init(frame: NSRect, isLead: Bool, screen: NSScreen) {
        self.isLead = isLead
        self.screen = screen
        super.init(frame: frame)
        let tracker = NSTrackingArea(rect: frame,
                                     options: [.mouseMoved, .activeAlways],
                                     owner: self)
        addTrackingArea(tracker)
    }

    required init?(coder: NSCoder) { fatalError("不支持 IB 初始化") }

    override var acceptsFirstResponder: Bool { true }

    /// 当前圈选矩形（屏幕点坐标，窗口局部）
    private func currentSelectionRect() -> NSRect? {
        guard let start = dragStart, let current = dragCurrent else { return nil }
        return NSRect(x: min(start.x, current.x),
                      y: min(start.y, current.y),
                      width: abs(current.x - start.x),
                      height: abs(current.y - start.y))
    }

    // MARK: 鼠标拖拽圈选

    override func mouseDown(with event: NSEvent) {
        dragStart = convert(event.locationInWindow, from: nil)
        dragCurrent = dragStart
        needsDisplay = true
    }

    override func mouseDragged(with event: NSEvent) {
        dragCurrent = convert(event.locationInWindow, from: nil)
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        guard let rect = currentSelectionRect(), rect.width > 4, rect.height > 4 else {
            // 太小的拖拽视为取消
            SelectionOverlayWindow.activeCancel?()
            return
        }
        finishSelection(with: rect)
    }

    /// 松手：截取圈选矩形 → 回调
    private func finishSelection(with rect: NSRect) {
        guard isLead else { return }
        guard ScreenCaptureManager.hasPermission() else {
            ScreenCaptureManager.requestPermission()
            SelectionOverlayWindow.activeCancel?()
            return
        }
        Task { [screen] in
            do {
                let image = try await ScreenCaptureManager.captureImage(screen: screen, rect: rect)
                await MainActor.run {
                    SelectionOverlayWindow.activeCompletion?(image, rect)
                }
            } catch {
                // 截图失败（权限被拒/失败）→ 走取消路径，由协调器给提示
                await MainActor.run {
                    SelectionOverlayWindow.activeCancel?()
                }
            }
        }
    }

    // MARK: 自绘

    override func draw(_ dirtyRect: NSRect) {
        // 全屏半透明黑
        NSColor.black.withAlphaComponent(0.25).setFill()
        dirtyRect.fill()
        guard let rect = selectionRect else { return }
        // 圈选区域：挖亮 + 白色描边
        NSColor.white.withAlphaComponent(0.06).setFill()
        rect.fill()
        NSColor.systemBlue.withAlphaComponent(0.9).setStroke()
        let border = NSBezierPath(rect: rect.insetBy(dx: 0.5, dy: 0.5))
        border.lineWidth = 1.5
        border.stroke()
    }
}

// MARK: - 结果浮窗

/// 结果面板单例：识别文本展示 + 复制 + 重问输入框。
@MainActor
public final class ResultPanelController {

    public static let shared = ResultPanelController()

    private var panel: NSPanel?
    private var hostingView: NSHostingView<CircleResultPanelView>?

    /// 面板当前文本（供测试/外部读取）
    public private(set) var currentText: String = ""

    private init() {}

    /// 显示（已存在则更新文本并前置）
    public func show(text: String, coordinator: CircleSearchCoordinator) {
        currentText = text
        if panel == nil {
            let content = CircleResultPanelView(coordinator: coordinator)
            let panel = NSPanel(
                contentRect: NSRect(x: 0, y: 0, width: 380, height: 260),
                styleMask: [.titled, .nonactivatingPanel, .closable],
                backing: .buffered, defer: false)
            panel.title = L("circle.panelTitle", "一圈即搜")
            panel.isFloatingPanel = true
            panel.level = .floating
            panel.isOpaque = false
            panel.backgroundColor = .clear
            panel.titleVisibility = .hidden
            panel.standardWindowButton(.closeButton)?.isHidden = false
            panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            let hosting = NSHostingView(rootView: content)
            panel.contentView = hosting
            hostingView = hosting
            self.panel = panel
        } else {
            hostingView?.rootView = CircleResultPanelView(coordinator: coordinator)
        }
        positionAndShow()
    }

    /// 更新文本（重问返回）
    public func update(text: String) {
        currentText = text
        if let existing = hostingView?.rootView.coordinator {
            hostingView?.rootView = CircleResultPanelView(coordinator: existing,
                                                          initialText: text)
            positionAndShow()
        }
    }

    public func hide() {
        panel?.orderOut(nil)
    }

    private func positionAndShow() {
        guard let panel else { return }
        if let screen = NSScreen.main {
            let frame = screen.visibleFrame
            panel.setFrameOrigin(NSPoint(x: frame.midX - panel.frame.width / 2,
                                         y: frame.maxY - panel.frame.height - 90))
        }
        panel.makeKeyAndOrderFront(nil)
    }
}

/// 结果面板 SwiftUI 视图：文本 + 复制 + 重问输入框（全程中文文案）
struct CircleResultPanelView: View {

    @ObservedObject var coordinator: CircleSearchCoordinator
    @State var initialText: String = ""
    @State private var question: String = ""
    @State private var copied = false

    init(coordinator: CircleSearchCoordinator, initialText: String? = nil) {
        self.coordinator = coordinator
        _initialText = State(initialValue: initialText ?? "")
    }

    /// 当前展示文本：优先最新识别结果
    private var displayText: String {
        if case let .result(text) = coordinator.phase { return text }
        if case let .failed(message) = coordinator.phase { return message }
        return initialText.isEmpty ? coordinator.lastQuestion : initialText
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Image(systemName: "sparkle.magnifyingglass")
                    .foregroundColor(.blue)
                Text(L("circle.panelTitle", "一圈即搜"))
                    .font(.system(size: 13, weight: .semibold))
                Spacer()
                if case .recognizing = coordinator.phase {
                    ProgressView().controlSize(.small)
                }
            }

            ScrollView {
                Text(displayText)
                    .font(.system(size: 12))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)
            }
            .frame(maxHeight: .infinity)

            HStack {
                Button {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(displayText, forType: .string)
                    copied = true
                } label: {
                    Label(copied ? L("circle.copied", "已复制") : L("circle.copy", "复制"),
                          systemImage: copied ? "checkmark" : "doc.on.doc")
                        .font(.system(size: 11))
                }
                .buttonStyle(.plain)

                Spacer()

                TextField(L("circle.askPlaceholder", "追问一句…"), text: $question, onCommit: submitQuestion)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 220)
                    .font(.system(size: 11))

                Button(action: submitQuestion) {
                    Image(systemName: "paperplane.fill")
                        .font(.system(size: 11))
                }
                .buttonStyle(.plain)
                .disabled(question.isEmpty)
            }
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(.ultraThinMaterial)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(Color.white.opacity(0.15), lineWidth: 1)
        )
    }

    private func submitQuestion() {
        let q = question.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return }
        question = ""
        coordinator.askAgain(question: q)
    }
}
