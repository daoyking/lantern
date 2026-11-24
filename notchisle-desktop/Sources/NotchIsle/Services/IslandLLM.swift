import Foundation
import Security

// MARK: - 岛灵 LLM 底座
//
// OpenAI 兼容的文本对话层：豆包优先，Ollama 回落。工具调用用同一份
// 注册表（GeminiToolRegistry.declarations）转成 OpenAI tools 形状，
// 这样「岛灵」与既有语音助手共享同一批本机能力。
//
// 安全约定：API Key 只从环境变量 / 钥匙串 / 用户目录的受限临时文件读取，
// 绝不写进仓库、日志或 UserDefaults。

// MARK: - 数据模型

public struct LLMToolCall: Equatable {
    public let id: String
    public let name: String
    public let argumentsJSON: String

    public init(id: String, name: String, argumentsJSON: String) {
        self.id = id
        self.name = name
        self.argumentsJSON = argumentsJSON
    }

    /// 解析后的参数；非法 JSON 视为空参数，调用方自行兜底默认值。
    public var arguments: [String: Any] {
        guard let data = argumentsJSON.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return [:]
        }
        return object
    }
}

public struct LLMChatMessage: Equatable {
    public let role: String          // system | user | assistant | tool
    public let content: String
    public let toolCallId: String?
    public let toolCalls: [LLMToolCall]

    public init(role: String, content: String,
                toolCallId: String? = nil, toolCalls: [LLMToolCall] = []) {
        self.role = role
        self.content = content
        self.toolCallId = toolCallId
        self.toolCalls = toolCalls
    }

    public static func system(_ text: String) -> LLMChatMessage {
        LLMChatMessage(role: "system", content: text)
    }

    public static func user(_ text: String) -> LLMChatMessage {
        LLMChatMessage(role: "user", content: text)
    }

    public static func assistant(_ text: String, toolCalls: [LLMToolCall] = []) -> LLMChatMessage {
        LLMChatMessage(role: "assistant", content: text, toolCalls: toolCalls)
    }

    public static func tool(id: String, text: String) -> LLMChatMessage {
        LLMChatMessage(role: "tool", content: text, toolCallId: id)
    }
}

public enum LLMError: Error, Equatable {
    case missingAPIKey
    case http(status: Int)
    case network(String)
    case emptyResponse
    case encodingFailed

    /// 面向用户的一句中文说明。
    public var userMessage: String {
        switch self {
        case .missingAPIKey:
            return "还没有配置豆包 API Key"
        case .http(let status):
            return "模型服务返回 HTTP \(status)"
        case .network(let detail):
            return "网络不通：\(detail)"
        case .emptyResponse:
            return "模型没有给出回答"
        case .encodingFailed:
            return "模型响应无法解析"
        }
    }
}

// MARK: - 提供方协议

public protocol ChatProviding: AnyObject {
    var providerName: String { get }
    func chat(messages: [LLMChatMessage], tools: [[String: Any]]) async throws -> LLMChatMessage
}

// MARK: - 请求体 / 响应解析

public enum LLMRequestBuilder {
    /// OpenAI chat/completions 请求体。tools 为空时省略工具字段，
    /// 便于本地小模型在不支持 tools 时也能正常对话。
    public static func makeBody(model: String,
                                messages: [LLMChatMessage],
                                tools: [[String: Any]]) -> [String: Any] {
        var body: [String: Any] = [
            "model": model,
            "messages": messages.map(jsonMessage),
            "temperature": 0.3,
            "stream": false,
        ]
        if !tools.isEmpty {
            body["tools"] = tools
            body["tool_choice"] = "auto"
        }
        return body
    }

    static func jsonMessage(_ message: LLMChatMessage) -> [String: Any] {
        var dict: [String: Any] = ["role": message.role]
        if message.role == "tool" {
            dict["content"] = message.content
            dict["tool_call_id"] = message.toolCallId ?? ""
            return dict
        }
        dict["content"] = message.content
        if !message.toolCalls.isEmpty {
            dict["tool_calls"] = message.toolCalls.map { call in
                [
                    "id": call.id,
                    "type": "function",
                    "function": ["name": call.name, "arguments": call.argumentsJSON],
                ]
            }
        }
        return dict
    }

    /// 解析 choices[0].message；支持工具调用与纯文本两种形态。
    /// 本地模型有时把工具调用写成正文里的 ```json 代码块，这里一并兼容。
    public static func parseResponse(_ data: Data) throws -> LLMChatMessage {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let choices = root["choices"] as? [[String: Any]],
              let message = choices.first?["message"] as? [String: Any] else {
            throw LLMError.encodingFailed
        }

        let content = (message["content"] as? String) ?? ""
        var calls: [LLMToolCall] = []

        if let rawCalls = message["tool_calls"] as? [[String: Any]] {
            for (index, item) in rawCalls.enumerated() {
                guard let function = item["function"] as? [String: Any],
                      let name = function["name"] as? String, !name.isEmpty else { continue }
                let arguments: String
                if let text = function["arguments"] as? String {
                    arguments = text
                } else if let object = function["arguments"],
                          let encoded = try? JSONSerialization.data(withJSONObject: object),
                          let text = String(data: encoded, encoding: .utf8) {
                    arguments = text
                } else {
                    arguments = "{}"
                }
                calls.append(LLMToolCall(id: (item["id"] as? String) ?? "call_\(index)",
                                         name: name,
                                         argumentsJSON: arguments))
            }
        }

        if calls.isEmpty, let inline = parseInlineToolCall(from: content) {
            calls = [inline]
        }

        if content.isEmpty && calls.isEmpty { throw LLMError.emptyResponse }
        return LLMChatMessage(role: "assistant", content: content, toolCalls: calls)
    }

    /// 从正文里的 JSON 片段提取 {"tool": "...", "args": {...}}。
    public static func parseInlineToolCall(from text: String) -> LLMToolCall? {
        var candidate = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if candidate.hasPrefix("```") {
            // 去掉首行 ```json / ``` 与结尾 ```
            var lines = candidate.components(separatedBy: "\n")
            if !lines.isEmpty { lines.removeFirst() }
            if lines.last?.trimmingCharacters(in: .whitespaces) == "```" { lines.removeLast() }
            candidate = lines.joined(separator: "\n")
        }
        guard let start = candidate.firstIndex(of: "{"),
              let end = candidate.lastIndex(of: "}"), start < end else { return nil }
        let jsonText = String(candidate[start...end])
        guard let data = jsonText.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let name = object["tool"] as? String, !name.isEmpty else { return nil }
        let args = (object["args"] as? [String: Any]) ?? [:]
        let argsData = (try? JSONSerialization.data(withJSONObject: args)) ?? Data("{}".utf8)
        let argsText = String(data: argsData, encoding: .utf8) ?? "{}"
        return LLMToolCall(id: "inline_\(name)", name: name, argumentsJSON: argsText)
    }

    /// Gemini 风格声明 → OpenAI tools 形状。
    public static func openAITools(fromGemini declarations: [[String: Any]]) -> [[String: Any]] {
        declarations.compactMap { declaration in
            guard let name = declaration["name"] as? String else { return nil }
            var function: [String: Any] = ["name": name]
            if let description = declaration["description"] as? String {
                function["description"] = description
            }
            if let parameters = declaration["parameters"] as? [String: Any] {
                function["parameters"] = parameters
            } else {
                function["parameters"] = ["type": "object", "properties": [String: Any]()]
            }
            return ["type": "function", "function": function]
        }
    }
}

// MARK: - 豆包（火山方舟）

public final class DoubaoChatClient: ChatProviding {
    public static let defaultEndpoint = URL(string: "https://ark.cn-beijing.volces.com/api/v3/chat/completions")!
    public static let defaultModel = "doubao-seed-2-1-lite-260915"

    public let providerName = "豆包"
    private let endpoint: URL
    private let model: String
    private let apiKey: String?
    private let session: URLSession

    public init(endpoint: URL = DoubaoChatClient.defaultEndpoint,
                model: String = DoubaoChatClient.defaultModel,
                apiKey: String? = nil,
                session: URLSession = .shared) {
        self.endpoint = endpoint
        self.model = model
        self.apiKey = apiKey
        self.session = session
    }

    public func chat(messages: [LLMChatMessage], tools: [[String: Any]]) async throws -> LLMChatMessage {
        let key = apiKey ?? LLMKeyResolver.resolve()
        guard let key, !key.isEmpty else { throw LLMError.missingAPIKey }
        let body = LLMRequestBuilder.makeBody(model: model, messages: messages, tools: tools)
        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.timeoutInterval = 45
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response): (Data, URLResponse)
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            throw LLMError.network(error.localizedDescription)
        }
        guard let http = response as? HTTPURLResponse else { throw LLMError.network("无 HTTP 响应") }
        guard http.statusCode == 200 else { throw LLMError.http(status: http.statusCode) }
        return try LLMRequestBuilder.parseResponse(data)
    }
}

// MARK: - Ollama（本机回落）

public final class OllamaChatClient: ChatProviding {
    public static let defaultEndpoint = URL(string: "http://127.0.0.1:11434/v1/chat/completions")!
    public static let defaultModel = "qwen2.5:3b"

    public let providerName = "本机 Ollama"
    private let endpoint: URL
    private let model: String
    private let session: URLSession

    public init(endpoint: URL = OllamaChatClient.defaultEndpoint,
                model: String = OllamaChatClient.defaultModel,
                session: URLSession = .shared) {
        self.endpoint = endpoint
        self.model = model
        self.session = session
    }

    public func chat(messages: [LLMChatMessage], tools: [[String: Any]]) async throws -> LLMChatMessage {
        let body = LLMRequestBuilder.makeBody(model: model, messages: messages, tools: tools)
        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.timeoutInterval = 120
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response): (Data, URLResponse)
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            throw LLMError.network(error.localizedDescription)
        }
        guard let http = response as? HTTPURLResponse else { throw LLMError.network("无 HTTP 响应") }
        guard http.statusCode == 200 else { throw LLMError.http(status: http.statusCode) }
        return try LLMRequestBuilder.parseResponse(data)
    }
}

// MARK: - Key 解析（env → 钥匙串 → 受限临时文件）

public enum LLMKeyResolver {
    public static let keychainService = "ark-agent-plan"
    public static let envVarName = "ARKCLI_AGENT_PLAN_API_KEY"
    public static let tempKeyFilePath = "/Users/jindy/.dsh/.agent-plan-key.tmp"

    public static func resolve() -> String? {
        if let value = ProcessInfo.processInfo.environment[envVarName]?
            .trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty {
            return value
        }
        if let value = readKeychain(service: keychainService), !value.isEmpty { return value }
        if let value = readTempKeyFile(), !value.isEmpty { return value }
        return nil
    }

    public static func readKeychain(service: String) -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    public static func readTempKeyFile() -> String? {
        guard let data = FileManager.default.contents(atPath: tempKeyFilePath),
              let text = String(data: data, encoding: .utf8) else { return nil }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
