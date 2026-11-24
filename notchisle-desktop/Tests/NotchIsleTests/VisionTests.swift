// VisionTests.swift — 一圈即搜视觉层的离线单测
//
// 覆盖：
//  - VisionKeyResolver 三级优先级（env → Keychain → 临时文件），依赖全部闭包注入
//  - VisionRequestBuilder 请求体格式（data URL 前缀、model、stream 字段）
//  - OpenAI 兼容响应解析（choices[0].message.content，字符串与分段数组两种形态）
//  - DoubaoVisionClient 缺 key 抛 missingAPIKey（构建请求前拦截，不触网）
//  - VisionCoordinator 多源降级语义（首个成功即返回；全败抛最后一个错误）
//
// 零外部依赖、零网络：所有外部读取均为注入 stub。

import XCTest
@testable import NotchIsle

final class VisionTests: XCTestCase {

    /// 仅占位的假 JPEG 体（真实客户端测试缺 key 时不会用到图像内容）
    private let jpegStub = Data([0xFF, 0xD8, 0xFF, 0xE0])

    /// 可编程的识别 stub：返回成功文本或抛出注入的错误
    private struct StubVision: VisionRecognizing {
        let name: String
        let outcome: Result<String, Error>
        var providerName: String { name }
        func recognize(imageJPEG: Data, prompt: String) async throws -> String {
            try outcome.get()
        }
    }

    // MARK: - VisionKeyResolver 三级优先级

    /// env 有值时最优先，且需去除首尾空白
    func testKeyResolverPrefersEnvironmentOverEverything() {
        let resolver = VisionKeyResolver(
            environment: { [VisionKeyResolver.envVarName: "  env-key  "] },
            keychainReader: { "chain-key" },
            fileReader: { "file-key" })
        XCTAssertEqual(resolver.resolve(), "env-key",
                       "env 优先级最高，且必须 trim 空白")
    }

    /// env 缺失或为纯空白 → 降级 Keychain
    func testKeyResolverFallsBackToKeychainWhenEnvEmpty() {
        let resolver = VisionKeyResolver(
            environment: { [:] },
            keychainReader: { " chain-key " },
            fileReader: { "file-key" })
        XCTAssertEqual(resolver.resolve(), "chain-key")
    }

    /// env、Keychain 皆缺 → 降级本地临时文件
    func testKeyResolverFallsBackToTempFileWhenChainEmpty() {
        let resolver = VisionKeyResolver(
            environment: { [:] },
            keychainReader: { nil },
            fileReader: { " file-key " })
        XCTAssertEqual(resolver.resolve(), "file-key")
    }

    /// 三级全空（缺失/空串/纯空白）→ nil，绝不返回空 key
    func testKeyResolverReturnsNilWhenAllSourcesEmpty() {
        let resolver = VisionKeyResolver(
            environment: { [VisionKeyResolver.envVarName: "   "] },
            keychainReader: { "" },
            fileReader: { nil })
        XCTAssertNil(resolver.resolve())
    }

    /// 锁定任务约定的常量名（改名会破坏与外部联调环境的契约）
    func testKeyResolverContractConstants() {
        XCTAssertEqual(VisionKeyResolver.envVarName, "ARKCLI_AGENT_PLAN_API_KEY")
        XCTAssertEqual(VisionKeyResolver.keychainService, "ark-agent-plan")
    }

    // MARK: - VisionRequestBuilder 请求体格式

    /// 请求体必须是 OpenAI 兼容 chat/completions 形态：
    /// model + messages[0]（text + image_url 两段）+ stream:false，
    /// 图像 URL 带固定前缀 "data:image/jpeg;base64,"
    func testMakeChatBodyFormat() throws {
        let body = try VisionRequestBuilder.makeChatBody(
            model: "doubao-test-model",
            imageJPEGBase64: "QUJD",
            prompt: "这是什么")

        let root = try XCTUnwrap(JSONSerialization.jsonObject(with: body) as? [String: Any])
        XCTAssertEqual(root["model"] as? String, "doubao-test-model")
        XCTAssertEqual(root["stream"] as? Bool, false)

        let messages = try XCTUnwrap(root["messages"] as? [[String: Any]])
        XCTAssertEqual(messages.count, 1)
        XCTAssertEqual(messages[0]["role"] as? String, "user")

        let content = try XCTUnwrap(messages[0]["content"] as? [[String: Any]])
        XCTAssertEqual(content.count, 2)
        XCTAssertEqual(content[0]["type"] as? String, "text")
        XCTAssertEqual(content[0]["text"] as? String, "这是什么")
        XCTAssertEqual(content[1]["type"] as? String, "image_url")
        let imageURL = try XCTUnwrap(content[1]["image_url"] as? [String: Any])
        XCTAssertEqual(imageURL["url"] as? String,
                       "data:image/jpeg;base64,QUJD",
                       "data URL 前缀必须是 data:image/jpeg;base64,")
    }

    /// dataURLPrefix 常量本身也要锁定（与 JPEG 编码器输出绑定）
    func testDataURLPrefixConstant() {
        XCTAssertEqual(VisionRequestBuilder.dataURLPrefix, "data:image/jpeg;base64,")
    }

    // MARK: - 响应解析

    /// 主流网关形态：choices[0].message.content 为字符串
    func testParseChatResponseStringContent() {
        let json = #"{"choices":[{"message":{"role":"assistant","content":"  这是茅台的股价走势图  "}}]}"#
        let parsed = VisionRequestBuilder.parseChatResponse(Data(json.utf8))
        XCTAssertEqual(parsed, "这是茅台的股价走势图", "字符串内容需去除首尾空白")
    }

    /// 个别网关形态：content 为分段数组，需拼接全部 text 段
    func testParseChatResponseSegmentedContent() {
        let json = #"{"choices":[{"message":{"content":[{"type":"text","text":"图中有 "},{"type":"text","text":"两队球员"}]}}]}"#
        let parsed = VisionRequestBuilder.parseChatResponse(Data(json.utf8))
        XCTAssertEqual(parsed, "图中有 两队球员")
    }

    /// 空内容、空 choices、非 JSON、缺 message → 一律 nil（上层抛 emptyResponse）
    func testParseChatResponseRejectsEmptyOrMalformed() {
        XCTAssertNil(VisionRequestBuilder.parseChatResponse(Data(#"{"choices":[{"message":{"content":"   "}}]}"#.utf8)))
        XCTAssertNil(VisionRequestBuilder.parseChatResponse(Data(#"{"choices":[]}"#.utf8)))
        XCTAssertNil(VisionRequestBuilder.parseChatResponse(Data("这不是 JSON".utf8)))
        XCTAssertNil(VisionRequestBuilder.parseChatResponse(Data(#"{"unrelated":1}"#.utf8)))
        XCTAssertNil(VisionRequestBuilder.parseChatResponse(Data()))
    }

    // MARK: - DoubaoVisionClient 缺 key 短路

    /// key 解析为 nil 时必须在建请求前抛 missingAPIKey（不会发起网络请求）
    func testDoubaoClientThrowsMissingAPIKeyWithoutKey() async {
        let resolver = VisionKeyResolver(environment: { [:] },
                                         keychainReader: { nil },
                                         fileReader: { nil })
        let client = DoubaoVisionClient(keyResolver: resolver)
        do {
            _ = try await client.recognize(imageJPEG: jpegStub, prompt: "测试")
            XCTFail("缺 key 必须抛 VisionError.missingAPIKey")
        } catch let error as VisionError {
            XCTAssertEqual(error, .missingAPIKey)
        } catch {
            XCTFail("错误类型必须是 VisionError，实际 \(error)")
        }
    }

    /// 锁定任务约定的模型与端点常量
    func testDoubaoClientContractConstants() {
        XCTAssertEqual(DoubaoVisionClient.defaultModel, "doubao-seed-2-1-lite-260915")
        XCTAssertEqual(DoubaoVisionClient.defaultEndpoint,
                       "https://ark.cn-beijing.volces.com/api/v3/chat/completions")
        XCTAssertEqual(OllamaVisionClient.defaultModel, "qwen2.5vl:3b")
        XCTAssertEqual(OllamaVisionClient.defaultEndpoint,
                       "http://127.0.0.1:11434/v1/chat/completions")
    }

    // MARK: - VisionCoordinator 多源降级

    /// 首源成功 → 直接返回，不触碰后续源
    func testCoordinatorReturnsFirstSuccessfulProvider() async throws {
        let coordinator = VisionCoordinator(providers: [
            StubVision(name: "豆包", outcome: .success("豆包结果")),
            StubVision(name: "Ollama", outcome: .success("Ollama 结果")),
        ])
        let text = try await coordinator.recognize(imageJPEG: jpegStub, prompt: "p")
        XCTAssertEqual(text, "豆包结果")
    }

    /// 首源失败 → 降级第二源；providerName 按链路拼接
    func testCoordinatorFallsBackToSecondProvider() async throws {
        let coordinator = VisionCoordinator(providers: [
            StubVision(name: "豆包", outcome: .failure(VisionError.http(status: 401))),
            StubVision(name: "Ollama", outcome: .success("本地结果")),
        ])
        XCTAssertEqual(coordinator.providerName, "豆包→Ollama")
        let text = try await coordinator.recognize(imageJPEG: jpegStub, prompt: "p")
        XCTAssertEqual(text, "本地结果")
    }

    /// 全部失败 → 抛出最后一个错误（UI 据此显示「识别服务不可用」）
    func testCoordinatorThrowsLastErrorWhenAllFail() async {
        let coordinator = VisionCoordinator(providers: [
            StubVision(name: "豆包", outcome: .failure(VisionError.http(status: 401))),
            StubVision(name: "Ollama", outcome: .failure(VisionError.network("连接被拒绝"))),
        ])
        do {
            _ = try await coordinator.recognize(imageJPEG: jpegStub, prompt: "p")
            XCTFail("全败必须抛错")
        } catch let error as VisionError {
            XCTAssertEqual(error, .network("连接被拒绝"), "应抛最后一个错误而非第一个")
        } catch {
            XCTFail("错误类型必须是 VisionError，实际 \(error)")
        }
    }
}
