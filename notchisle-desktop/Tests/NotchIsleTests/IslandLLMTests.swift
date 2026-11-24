import XCTest
@testable import NotchIsle

final class IslandLLMTests: XCTestCase {

    // MARK: - 请求体

    func testRequestBodyCarriesRolesToolsAndStreamFlag() throws {
        let messages: [LLMChatMessage] = [
            .system("你是岛灵"),
            .user("设一个 5 分钟计时器"),
            .assistant("", toolCalls: [LLMToolCall(id: "call_1", name: "start_timer", argumentsJSON: "{\"minutes\":5}")]),
            .tool(id: "call_1", text: "{\"result\":\"timer started\"}"),
        ]
        let tools = LLMRequestBuilder.openAITools(fromGemini: GeminiToolRegistry.declarations)
        let body = LLMRequestBuilder.makeBody(model: "m", messages: messages, tools: tools)

        XCTAssertEqual(body["model"] as? String, "m")
        XCTAssertEqual(body["stream"] as? Bool, false)
        XCTAssertEqual(body["tool_choice"] as? String, "auto")

        let encoded = try XCTUnwrap(body["messages"] as? [[String: Any]])
        XCTAssertEqual(encoded.count, 4)
        XCTAssertEqual(encoded[0]["role"] as? String, "system")
        XCTAssertEqual(encoded[3]["role"] as? String, "tool")
        XCTAssertEqual(encoded[3]["tool_call_id"] as? String, "call_1")

        let call = try XCTUnwrap((encoded[2]["tool_calls"] as? [[String: Any]])?.first)
        let function = try XCTUnwrap(call["function"] as? [String: Any])
        XCTAssertEqual(function["name"] as? String, "start_timer")
        XCTAssertEqual(function["arguments"] as? String, "{\"minutes\":5}")

        let sentTools = try XCTUnwrap(body["tools"] as? [[String: Any]])
        XCTAssertEqual(sentTools.count, GeminiToolRegistry.declarations.count)
        XCTAssertEqual(sentTools.first?["type"] as? String, "function")
    }

    func testEmptyToolsAreOmitted() {
        let body = LLMRequestBuilder.makeBody(model: "m", messages: [.user("hi")], tools: [])
        XCTAssertNil(body["tools"])
        XCTAssertNil(body["tool_choice"])
    }

    // MARK: - 响应解析

    func testParseToolCallResponse() throws {
        let json = """
        {"choices":[{"message":{"role":"assistant","content":"","tool_calls":[
          {"id":"call_9","type":"function","function":{"name":"battery_level","arguments":"{}"}}]}}]}
        """
        let reply = try LLMRequestBuilder.parseResponse(Data(json.utf8))
        XCTAssertEqual(reply.toolCalls.count, 1)
        XCTAssertEqual(reply.toolCalls[0].name, "battery_level")
        XCTAssertEqual(reply.toolCalls[0].id, "call_9")
        XCTAssertEqual(reply.toolCalls[0].arguments.count, 0)
    }

    func testParsePlainTextResponse() throws {
        let json = """
        {"choices":[{"message":{"role":"assistant","content":"电量 82%。"}}]}
        """
        let reply = try LLMRequestBuilder.parseResponse(Data(json.utf8))
        XCTAssertEqual(reply.content, "电量 82%。")
        XCTAssertTrue(reply.toolCalls.isEmpty)
    }

    func testParseInlineFencedToolCall() throws {
        let json = """
        {"choices":[{"message":{"role":"assistant","content":"```json\\n{\\"tool\\":\\"start_timer\\",\\"args\\":{\\"minutes\\":3}}\\n```"}}]}
        """
        let reply = try LLMRequestBuilder.parseResponse(Data(json.utf8))
        XCTAssertEqual(reply.toolCalls.count, 1)
        XCTAssertEqual(reply.toolCalls[0].name, "start_timer")
        XCTAssertEqual(reply.toolCalls[0].arguments["minutes"] as? Int, 3)
    }

    func testMalformedBodyThrowsEncodingFailed() {
        XCTAssertThrowsError(try LLMRequestBuilder.parseResponse(Data("{}".utf8))) { error in
            XCTAssertEqual(error as? LLMError, .encodingFailed)
        }
    }

    // MARK: - 缺 Key

    func testDoubaoWithoutKeyFailsFast() async {
        let client = DoubaoChatClient(apiKey: "")
        do {
            _ = try await client.chat(messages: [.user("hi")], tools: [])
            XCTFail("应当抛 missingAPIKey")
        } catch {
            XCTAssertEqual(error as? LLMError, .missingAPIKey)
        }
    }

    // MARK: - 智能体回路

    func testAgentExecutesToolThenAnswers() async {
        let provider = ScriptedProvider(replies: [
            .success(.assistant("", toolCalls: [LLMToolCall(id: "c1", name: "start_timer",
                                                           argumentsJSON: "{\"minutes\":5}")])),
            .success(.assistant("好，5 分钟后提醒你。")),
        ])
        var executed: [(String, [String: Any])] = []
        let agent = await IslandAgentService(providers: [provider],
                                             toolExecutor: { name, args in
            executed.append((name, args))
            return "{\"result\":\"timer started for 5 minutes\"}"
        })

        await agent.send("设一个 5 分钟计时器")

        XCTAssertEqual(executed.count, 1)
        XCTAssertEqual(executed[0].0, "start_timer")
        XCTAssertEqual(executed[0].1["minutes"] as? Int, 5)

        let texts = await agent.bubbles.map(\.text)
        XCTAssertEqual(texts.first, "设一个 5 分钟计时器")
        XCTAssertTrue(texts.contains { $0.contains("已启动计时器") })
        XCTAssertEqual(texts.last, "好，5 分钟后提醒你。")
        let label = await agent.providerLabel
        XCTAssertEqual(label, "测试后端")
    }

    func testAgentFallsBackToSecondProvider() async {
        let broken = ScriptedProvider(name: "坏后端", replies: [.failure(LLMError.network("不通"))])
        let healthy = ScriptedProvider(name: "好后端", replies: [.success(.assistant("在的。"))])
        let agent = await IslandAgentService(providers: [broken, healthy], toolExecutor: { _, _ in "{}" })

        await agent.send("在吗")

        let texts = await agent.bubbles.map(\.text)
        XCTAssertEqual(texts.last, "在的。")
        let label = await agent.providerLabel
        XCTAssertEqual(label, "好后端")
    }

    func testAgentReportsWhenAllProvidersFail() async {
        let broken = ScriptedProvider(replies: [.failure(LLMError.missingAPIKey)])
        let agent = await IslandAgentService(providers: [broken], toolExecutor: { _, _ in "{}" })

        await agent.send("在吗")

        let error = await agent.lastError
        XCTAssertTrue(error?.contains("没有配置豆包 API Key") == true)
        let texts = await agent.bubbles.map(\.text)
        XCTAssertTrue(texts.last?.contains("暂时连不上模型") == true)
    }

    // MARK: - 工具展示文案

    func testToolSummaryFlattensJSON() {
        XCTAssertEqual(IslandAgentService.summary(of: "{\"result\":\"battery 82%\"}"), "battery 82%")
        XCTAssertEqual(IslandAgentService.summary(of: "{\"error\":\"unknown app: Foo\"}"), "失败：unknown app: Foo")
        XCTAssertEqual(IslandAgentService.displayName(for: "open_app"), "已打开应用")
    }

    // MARK: - 本机 Ollama 实跑（NOTCHISLE_LIVE_LLM=1 时启用）

    func testLiveOllamaRoundTrip() async throws {
        guard ProcessInfo.processInfo.environment["NOTCHISLE_LIVE_LLM"] == "1" else {
            throw XCTSkip("设置 NOTCHISLE_LIVE_LLM=1 才跑真实 Ollama 请求")
        }
        let client = OllamaChatClient()
        let reply = try await client.chat(messages: [
            .system("只回答一个数字，不要解释。"),
            .user("1+1 等于几？"),
        ], tools: [])
        XCTAssertFalse(reply.content.isEmpty)
        print("Ollama 回复：\(reply.content)")
    }

    func testLiveOllamaToolLoop() async throws {
        guard ProcessInfo.processInfo.environment["NOTCHISLE_LIVE_LLM"] == "1" else {
            throw XCTSkip("设置 NOTCHISLE_LIVE_LLM=1 才跑真实 Ollama 请求")
        }
        var called: [String] = []
        let agent = await IslandAgentService(providers: [OllamaChatClient()], toolExecutor: { name, _ in
            called.append(name)
            return "{\"result\":\"82%\"}"
        })
        await agent.send("先用工具 battery_level 查电量，再用一句话告诉我结果。")
        let texts = await agent.bubbles.map(\.text)
        print("实跑工具调用：\(called)｜气泡：\(texts)")
        XCTAssertFalse(texts.isEmpty)
        let last = await agent.bubbles.last
        XCTAssertTrue((last?.text.isEmpty ?? true) == false)
    }
}

// MARK: - 脚本化后端

final class ScriptedProvider: ChatProviding {
    let providerName: String
    private var replies: [Result<LLMChatMessage, Error>]
    private(set) var receivedMessages: [[LLMChatMessage]] = []

    init(name: String = "测试后端", replies: [Result<LLMChatMessage, Error>]) {
        self.providerName = name
        self.replies = replies
    }

    func chat(messages: [LLMChatMessage], tools: [[String: Any]]) async throws -> LLMChatMessage {
        receivedMessages.append(messages)
        guard !replies.isEmpty else { throw LLMError.emptyResponse }
        return try replies.removeFirst().get()
    }
}
