import Foundation

// MARK: - 岛灵：桌面智能体（文本）
//
// 复用 GeminiToolRegistry 的 8 个本机工具（定时器、启动应用、媒体键、
// 电量、剪贴板），模型后端走 IslandLLM：豆包优先、失败自动回落本机
// Ollama。对话历史只在内存里，退出即清空。

@MainActor
public final class IslandAgentService: ObservableObject {
    public struct Bubble: Identifiable, Equatable {
        public let id: UUID
        public let isUser: Bool
        public let isTool: Bool
        public let text: String

        public init(id: UUID = UUID(), isUser: Bool, isTool: Bool, text: String) {
            self.id = id
            self.isUser = isUser
            self.isTool = isTool
            self.text = text
        }
    }

    public static let shared = IslandAgentService()

    @Published public private(set) var bubbles: [Bubble] = []
    @Published public private(set) var isBusy = false
    @Published public private(set) var lastError: String?
    /// 最近一次成功响应的后端名（豆包 / 本机 Ollama）。
    @Published public private(set) var providerLabel = ""

    private var history: [LLMChatMessage] = []
    private let providers: [ChatProviding]
    private let toolExecutor: (String, [String: Any]) -> String
    private let maxRounds = 4

    static let systemPrompt = """
    你是「岛灵」，灵屿 NotchIsle 的桌面助手，运行在 macOS 菜单栏与灵动岛上。
    回答用简体中文，直接、克制，不要客套话，一般不超过三句话。
    你可以调用本机工具：设置/取消计时器、打开应用、控制音乐播放、查询电量、读取剪贴板最近记录。
    需要动手时直接调用工具，不要只描述步骤；工具返回后，用一句话告诉用户结果。
    你不知道的事情就直说不知道，不要编造。
    """

    public init(providers: [ChatProviding] = IslandAgentService.defaultProviders(),
                toolExecutor: @escaping (String, [String: Any]) -> String = { name, args in
                    GeminiToolRegistry.execute(name: name, args: args)
                }) {
        self.providers = providers
        self.toolExecutor = toolExecutor
    }

    nonisolated public static func defaultProviders() -> [ChatProviding] {
        [DoubaoChatClient(), OllamaChatClient()]
    }

    public var isEmpty: Bool { bubbles.isEmpty }

    public func reset() {
        bubbles.removeAll()
        history.removeAll()
        lastError = nil
        providerLabel = ""
    }

    /// 发送一条用户消息；工具调用会自动往返，最多 maxRounds 轮。
    public func send(_ text: String) async {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !isBusy else { return }

        isBusy = true
        lastError = nil
        bubbles.append(Bubble(isUser: true, isTool: false, text: trimmed))
        history.append(.user(trimmed))
        defer { isBusy = false }

        let tools = LLMRequestBuilder.openAITools(fromGemini: GeminiToolRegistry.declarations)
        var failures: [String] = []

        for provider in providers {
            do {
                let answer = try await converse(with: provider, tools: tools)
                providerLabel = provider.providerName
                bubbles.append(Bubble(isUser: false, isTool: false, text: answer))
                return
            } catch {
                failures.append("\(provider.providerName)：\(Self.describe(error))")
            }
        }

        let summary = failures.joined(separator: "；")
        lastError = summary
        bubbles.append(Bubble(isUser: false, isTool: true,
                              text: "暂时连不上模型（\(summary)）。可以在设置里确认 API Key，或先启动本机 Ollama。"))
    }

    // MARK: - 单后端对话循环

    private func converse(with provider: ChatProviding, tools: [[String: Any]]) async throws -> String {
        var messages = [LLMChatMessage.system(Self.systemPrompt)] + history
        var toolsUsed: [[String: Any]] = tools

        for _ in 0..<maxRounds {
            let reply: LLMChatMessage
            do {
                reply = try await provider.chat(messages: messages, tools: toolsUsed)
            } catch LLMError.http(status: 400) where !toolsUsed.isEmpty {
                // 本地模型可能不支持 tools 参数：去掉工具再试一次，正文里
                // 让它用 JSON 表达动作，交给 parseInlineToolCall 兜底。
                toolsUsed = []
                messages[0] = .system(Self.systemPrompt + "\n若需要调用工具，只输出一行 JSON：{\"tool\":\"名字\",\"args\":{...}}，不要输出其它文字。")
                continue
            }

            guard !reply.toolCalls.isEmpty else {
                let answer = reply.content.trimmingCharacters(in: .whitespacesAndNewlines)
                history.append(.assistant(answer))
                return answer
            }

            history.append(.assistant(reply.content, toolCalls: reply.toolCalls))
            messages.append(.assistant(reply.content, toolCalls: reply.toolCalls))

            for call in reply.toolCalls {
                let result = toolExecutor(call.name, call.arguments)
                let toolMessage = LLMChatMessage.tool(id: call.id, text: result)
                history.append(toolMessage)
                messages.append(toolMessage)
                bubbles.append(Bubble(isUser: false, isTool: true,
                                      text: "\(Self.displayName(for: call.name)) · \(Self.summary(of: result))"))
            }
        }

        throw LLMError.emptyResponse
    }

    // MARK: - 展示

    nonisolated static func describe(_ error: Error) -> String {
        if let llm = error as? LLMError { return llm.userMessage }
        return error.localizedDescription
    }

    nonisolated static func displayName(for tool: String) -> String {
        switch tool {
        case "start_timer": return "已启动计时器"
        case "cancel_timer": return "已取消计时器"
        case "open_app": return "已打开应用"
        case "music_play_pause": return "音乐播放/暂停"
        case "music_next_track": return "下一首"
        case "music_previous_track": return "上一首"
        case "battery_level": return "电量"
        case "clipboard_recent": return "剪贴板"
        default: return tool
        }
    }

    /// 工具返回的 JSON 压成一行人话，避免气泡里滚动大段结构。
    nonisolated static func summary(of result: String) -> String {
        guard let data = result.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return String(result.prefix(80))
        }
        if let value = object["result"] { return "\(value)" }
        if let error = object["error"] { return "失败：\(error)" }
        return String(result.prefix(80))
    }
}
