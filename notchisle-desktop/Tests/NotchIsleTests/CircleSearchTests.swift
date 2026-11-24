// CircleSearchTests.swift — 一圈即搜协调器与热键解析的离线单测
//
// 覆盖：
//  - CircleSearchCoordinator 状态机：idle → selecting → recognizing → result / failed
//  - 识别失败路径的错误文案映射（missingAPIKey → circle.noKey；其余 → circle.unavailable）
//  - askAgain 重问：无历史图为 no-op；有图复用压缩图并记录 lastQuestion
//  - HotKeyParser：解析 / 规范化序列化 / 往返 / load-save 持久化（注入 UserDefaults）
//  - ImageCompressor：质量阶梯契约与 maxBytes 约束
//
// 注意：coordinator 为 @MainActor 类，测试方法逐个标 @MainActor。
// 成功路径会触发 ResultPanelController.shared.show（创建 NSPanel），
// 测试结束必须 hide() 回收；遮罩窗由 cancelSelection().end() 回收。
// 零外部依赖、零网络：识别器全部为注入 stub。

import XCTest
@testable import NotchIsle

@MainActor
final class CircleSearchTests: XCTestCase {

    // MARK: - 公共工具

    /// 4×4 白色 CGImage（压缩链路可用）
    private func tinyImage() -> CGImage {
        let width = 4, height = 4
        let context = CGContext(data: nil, width: width, height: height,
                                bitsPerComponent: 8, bytesPerRow: width * 4,
                                space: CGColorSpaceCreateDeviceRGB(),
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        return context.makeImage()!
    }

    /// 可编程识别 stub：闭包驱动（每次调用现取结果，index 为第几次调用），记录收到的 prompt
    private final class ClosureVision: VisionRecognizing, @unchecked Sendable {
        let name = "closure"
        var providerName: String { name }
        private let lock = NSLock()
        private var prompts: [String] = []
        private let handler: @Sendable (Data, String, Int) throws -> String
        private var calls = 0

        init(handler: @escaping @Sendable (Data, String, Int) throws -> String) {
            self.handler = handler
        }

        func recognize(imageJPEG: Data, prompt: String) async throws -> String {
            lock.lock()
            let index = calls
            calls += 1
            prompts.append(prompt)
            lock.unlock()
            return try handler(imageJPEG, prompt, index)
        }

        func recordedPrompts() -> [String] {
            lock.lock(); defer { lock.unlock() }
            return prompts
        }
    }

    /// 轮询等待识别异步完成（stub 无延迟，2s 足够）
    private func waitPhaseDone(_ coordinator: CircleSearchCoordinator) async -> CircleSearchCoordinator.Phase {
        let deadline = Date().addingTimeInterval(2)
        while Date() < deadline {
            if coordinator.phase != .recognizing { return coordinator.phase }
            try? await Task.sleep(nanoseconds: 20_000_000)
        }
        return coordinator.phase
    }

    /// 任务约定的默认文案（测试进程 L() 恒回退默认值）
    private let defaultPrompt = "请识别并总结这张截图里的内容，用简体中文回答；如有文字请先完整转写。"
    private let noKeyMessage = "未找到豆包 API Key，且本地识别服务不可用"
    private let unavailableMessage = "识别服务不可用"

    // MARK: - 初始状态

    func testInitialPhaseIsIdle() {
        let coordinator = CircleSearchCoordinator(recognizer: ClosureVision { _, _, _ in "x" })
        XCTAssertEqual(coordinator.phase, .idle)
        XCTAssertNil(coordinator.lastImageJPEG)
        XCTAssertEqual(coordinator.lastQuestion, "")
    }

    // MARK: - 圈选进入/退出

    func testBeginSelectionEntersSelectingAndCancelReturnsIdle() {
        let coordinator = CircleSearchCoordinator(recognizer: ClosureVision { _, _, _ in "x" })
        defer { coordinator.cancelSelection() } // 保证遮罩窗在任何断言路径下都被回收
        coordinator.beginSelection()
        XCTAssertEqual(coordinator.phase, .selecting, "begin 后进入圈选态")
        coordinator.cancelSelection()
        XCTAssertEqual(coordinator.phase, .idle, "Esc/取消 → 回到 idle")
    }

    func testBeginSelectionIsIdempotentWhileSelecting() {
        let coordinator = CircleSearchCoordinator(recognizer: ClosureVision { _, _, _ in "x" })
        defer { coordinator.cancelSelection() }
        coordinator.beginSelection()
        coordinator.beginSelection() // 第二次应被 guard 挡掉（不重建遮罩）
        XCTAssertEqual(coordinator.phase, .selecting)
        coordinator.cancelSelection()
        XCTAssertEqual(coordinator.phase, .idle)
    }

    // MARK: - 识别成功

    func testHandleSelectionSuccessFlow() async {
        let vision = ClosureVision { _, _, _ in "这是两队球员的截图摘要" }
        let coordinator = CircleSearchCoordinator(recognizer: vision)
        defer { ResultPanelController.shared.hide() }

        coordinator.handleSelection(image: tinyImage(), screenRect: NSRect(x: 0, y: 0, width: 4, height: 4))
        XCTAssertEqual(coordinator.phase, .recognizing, "同步先进入识别中")

        let phase = await waitPhaseDone(coordinator)
        XCTAssertEqual(phase, .result(text: "这是两队球员的截图摘要"))
        XCTAssertNotNil(coordinator.lastImageJPEG, "成功后缓存压缩图供重问")
        XCTAssertEqual(coordinator.lastQuestion, "", "首次识别不记录问题")
        XCTAssertEqual(vision.recordedPrompts(), [defaultPrompt],
                       "识别 prompt 取 circle.defaultPrompt 默认文案")
    }

    // MARK: - 识别失败

    /// 缺 key → circle.noKey 文案；不缓存图像
    func testHandleSelectionMissingKeyMapsToNoKeyMessage() async {
        let vision = ClosureVision { _, _, _ in throw VisionError.missingAPIKey }
        let coordinator = CircleSearchCoordinator(recognizer: vision)

        coordinator.handleSelection(image: tinyImage(), screenRect: .zero)
        let phase = await waitPhaseDone(coordinator)
        XCTAssertEqual(phase, .failed(message: noKeyMessage))
        XCTAssertNil(coordinator.lastImageJPEG, "失败路径不缓存图像")
    }

    /// 其他错误（网络/解析）→ circle.unavailable 文案
    func testHandleSelectionOtherErrorMapsToUnavailableMessage() async {
        let vision = ClosureVision { _, _, _ in throw VisionError.network("连接被拒绝") }
        let coordinator = CircleSearchCoordinator(recognizer: vision)

        coordinator.handleSelection(image: tinyImage(), screenRect: .zero)
        let phase = await waitPhaseDone(coordinator)
        XCTAssertEqual(phase, .failed(message: unavailableMessage))
    }

    /// 失败后可以直接重新圈选（failed 不锁死状态机）
    func testFailedStateAllowsRecoveryViaNewSelection() async {
        let vision = ClosureVision { _, _, index in
            if index == 0 { throw VisionError.emptyResponse }
            return "重试成功"
        }
        let coordinator = CircleSearchCoordinator(recognizer: vision)
        defer { ResultPanelController.shared.hide() }

        coordinator.handleSelection(image: tinyImage(), screenRect: .zero)
        var phase = await waitPhaseDone(coordinator)
        XCTAssertEqual(phase, .failed(message: unavailableMessage))

        coordinator.beginSelection() // 失败态允许再次发起
        XCTAssertEqual(coordinator.phase, .selecting)
        coordinator.cancelSelection()

        coordinator.handleSelection(image: tinyImage(), screenRect: .zero)
        phase = await waitPhaseDone(coordinator)
        XCTAssertEqual(phase, .result(text: "重试成功"))
    }

    // MARK: - 重问

    func testAskAgainWithoutImageIsNoop() {
        let vision = ClosureVision { _, _, _ in "x" }
        let coordinator = CircleSearchCoordinator(recognizer: vision)
        coordinator.askAgain(question: "这是谁？")
        XCTAssertEqual(coordinator.phase, .idle, "无历史图 → 直接 return，状态不变")
        XCTAssertTrue(vision.recordedPrompts().isEmpty, "不应触达识别器")
    }

    func testAskAgainReusesImageAndSetsQuestion() async {
        let vision = ClosureVision { _, prompt, index in
            index == 0 ? "首次摘要" : "追问结果"
        }
        let coordinator = CircleSearchCoordinator(recognizer: vision)
        defer { ResultPanelController.shared.hide() }

        coordinator.handleSelection(image: tinyImage(), screenRect: .zero)
        let first = await waitPhaseDone(coordinator)
        XCTAssertEqual(first, .result(text: "首次摘要"))

        coordinator.askAgain(question: "画面里有几名球员？")
        XCTAssertEqual(coordinator.phase, .recognizing)
        let second = await waitPhaseDone(coordinator)
        XCTAssertEqual(second, .result(text: "追问结果"))
        XCTAssertEqual(coordinator.lastQuestion, "画面里有几名球员？")
        XCTAssertEqual(vision.recordedPrompts().count, 2, "重问复用缓存图，不再截屏")
    }

    func testAskAgainFailureMapsToUnavailableMessage() async {
        let vision = ClosureVision { _, _, index in
            if index == 0 { return "首次摘要" }
            throw URLError(.timedOut)
        }
        let coordinator = CircleSearchCoordinator(recognizer: vision)

        coordinator.handleSelection(image: tinyImage(), screenRect: .zero)
        let first = await waitPhaseDone(coordinator)
        XCTAssertEqual(first, .result(text: "首次摘要"))

        coordinator.askAgain(question: "重问失败一次")
        let phase = await waitPhaseDone(coordinator)
        XCTAssertEqual(phase, .failed(message: unavailableMessage),
                       "重问失败同样映射 unavailable 文案")
    }

    // MARK: - Phase Equatable（状态机判断依赖）

    func testPhaseEqualitySemantics() {
        XCTAssertEqual(CircleSearchCoordinator.Phase.result(text: "a"), .result(text: "a"))
        XCTAssertNotEqual(CircleSearchCoordinator.Phase.result(text: "a"), .result(text: "b"))
        XCTAssertNotEqual(CircleSearchCoordinator.Phase.result(text: "a"),
                          .failed(message: "a"), "不同 case 即使负载相同也不相等")
        XCTAssertNotEqual(CircleSearchCoordinator.Phase.idle, .selecting)
    }

    // MARK: - HotKeyParser

    func testParseCanonicalDefaultHotKey() {
        XCTAssertEqual(HotKeyParser.parse("option+shift+s"), HotKeyParser.defaultSpec)
        XCTAssertEqual(HotKeyParser.parse("OPTION + SHIFT + S"),
                       HotKeyParser.defaultSpec, "大小写与空白不敏感")
        XCTAssertEqual(HotKeyParser.parse("alt+s"),
                       HotKeySpec(carbonFlags: HotKeySpec.optionFlag, keyCode: 1),
                       "alt 是 option 别名")
    }

    func testParseDigitKey() {
        let spec = try! XCTUnwrap(HotKeyParser.parse("cmd+1"))
        XCTAssertEqual(spec.keyCode, 18, "数字 1 的 ANSI 键码")
        XCTAssertEqual(spec.carbonFlags, HotKeySpec.cmdFlag)
        XCTAssertEqual(HotKeyParser.serialize(spec), "cmd+1")
    }

    func testParseRejectsInvalidSpecs() {
        XCTAssertNil(HotKeyParser.parse(""), "空串")
        XCTAssertNil(HotKeyParser.parse("s"), "缺修饰键")
        XCTAssertNil(HotKeyParser.parse("option"), "只有修饰键")
        XCTAssertNil(HotKeyParser.parse("option+@@"), "主键必须单字符且在键码表内")
        XCTAssertNil(HotKeyParser.parse("option+zz"), "多字符主键")
        XCTAssertNil(HotKeyParser.parse("option+f13"), "未收录键码")
    }

    /// 序列化修饰词固定顺序 control+option+shift+cmd+key
    func testSerializeCanonicalOrderAndRoundTrip() {
        let all = HotKeySpec(carbonFlags: HotKeySpec.cmdFlag | HotKeySpec.controlFlag
                             | HotKeySpec.optionFlag | HotKeySpec.shiftFlag,
                             keyCode: HotKeyParser.letterKeyCodes["c"]!)
        XCTAssertEqual(HotKeyParser.serialize(all), "control+option+shift+cmd+c")

        // 任意书写顺序 → 往返后统一为规范顺序
        for raw in ["cmd+ctrl+option+shift+d", "shift+cmd+d", "ctrl+alt+d"] {
            let spec = try! XCTUnwrap(HotKeyParser.parse(raw))
            let canonical = HotKeyParser.serialize(spec)
            XCTAssertEqual(HotKeyParser.parse(canonical), spec, "\(raw) → \(canonical) 必须往返一致")
        }
        XCTAssertEqual(HotKeyParser.serialize(HotKeyParser.defaultSpec), "option+shift+s")
    }

    /// load/save 持久化：空 → 默认 ⌥⇧S；非法存储值 → 回落默认
    func testHotKeyLoadSaveWithInjectedDefaults() {
        let suite = "CircleSearchTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }

        XCTAssertEqual(HotKeyParser.load(from: defaults), HotKeyParser.defaultSpec,
                       "无存储值 → 默认热键")

        HotKeyParser.save(try! XCTUnwrap(HotKeyParser.parse("cmd+k")), to: defaults)
        XCTAssertEqual(HotKeyParser.load(from: defaults),
                       try! XCTUnwrap(HotKeyParser.parse("cmd+k")), "存取往返")

        defaults.set("garbage-spec", forKey: DefaultsKey.circleSearchHotkey.rawValue)
        XCTAssertEqual(HotKeyParser.load(from: defaults), HotKeyParser.defaultSpec,
                       "存储值非法 → 回落默认")
    }

    // MARK: - ImageCompressor

    /// 质量阶梯契约与 maxBytes 约束（4×4 小图远小于 1.5MB，首轮即达标）
    func testImageCompressorProducesJPEGWithinLimit() throws {
        XCTAssertEqual(ImageCompressor.qualityLadder, [0.9, 0.7, 0.5, 0.35, 0.25])
        let jpeg = try XCTUnwrap(ImageCompressor.jpegData(from: tinyImage()))
        XCTAssertLessThanOrEqual(jpeg.count, 1_500_000)
        XCTAssertEqual(jpeg[0], 0xFF, "JPEG 魔数")
        XCTAssertEqual(jpeg[1], 0xD8)
    }

    /// 极小 maxBytes：阶梯用尽仍返回最后一次编码结果（不返回 nil）
    func testImageCompressorClampsWhenLadderExhausted() throws {
        let jpeg = ImageCompressor.jpegData(from: tinyImage(), maxBytes: 1)
        XCTAssertNotNil(jpeg, "阶梯兜底返回最后一次结果，由调用方取舍")
    }
}

/// 非 throws 方法里使用的 XCTUnwrap 简化包装（成员可见性优于全局函数，签名兼容 try!/try）
private extension XCTestCase {
    func XCTUnwrap<T>(_ value: T?, file: StaticString = #file, line: UInt = #line) throws -> T {
        guard let value else {
            XCTFail("值为 nil", file: file, line: line)
            throw NSError(domain: "CircleSearchTests.unwrap", code: 0)
        }
        return value
    }
}
