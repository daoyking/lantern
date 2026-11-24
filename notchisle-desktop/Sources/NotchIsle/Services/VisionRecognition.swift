// VisionRecognition.swift — 一圈即搜的多模态 LLM 后端
//
// 抽象层设计：
//   VisionRecognizing（协议）—— 输入 JPEG 图像 + 提示词，返回识别文本。
//   生产实现：DoubaoVisionClient（豆包，主）→ OllamaVisionClient（本地，回落）。
//   VisionCoordinator 按顺序尝试，任一成功即返回；全部失败抛出最后错误。
//   测试注入 mock / URLProtocol stub，不依赖真实网络。
//
// 安全约束（硬性）：
//   * API Key 运行时解析：环境变量 → Keychain → 本地临时文件。
//   * 严禁把 key 硬编码进源码、打印、写日志或提交进 git。
//   * 图像 JPEG 分级压缩至 ≤1.5MB 后再上传。

import Foundation
import AppKit

// MARK: - 协议与错误

/// 多模态识别协议。实现方负责请求体构建、HTTP 调用与响应解析。
public protocol VisionRecognizing: Sendable {
    /// 提供方名称（UI 归属显示，如「豆包」「Ollama」）
    var providerName: String { get }
    /// 识别一张 JPEG 图像，返回文本结果。失败抛 VisionError。
    func recognize(imageJPEG: Data, prompt: String) async throws -> String
}

/// 识别层统一错误类型（可比较，便于单测断言降级路径）
public enum VisionError: Error, Equatable, Sendable {
    /// 未找到豆包 API Key
    case missingAPIKey
    /// HTTP 状态码异常（401/429/5xx…）
    case http(status: Int)
    /// 网络层失败（超时/断连/无效响应）
    case network(String)
    /// 响应 200 但没有可用内容
    case emptyResponse
    /// 请求体编码失败
    case encodingFailed
}

// MARK: - 请求体构建（纯函数，供单测锁定格式）

/// OpenAI 兼容 chat/completions 请求体与响应的构建/解析。
/// 豆包与 Ollama 均采用该格式，因此共用一套实现。
public enum VisionRequestBuilder {

    /// 图像消息体的 data URL 前缀
    static let dataURLPrefix = "data:image/jpeg;base64,"

    /// 构建 chat/completions 请求体：
    /// messages[0].content = [ {type:"text"}, {type:"image_url", image_url:{url:"data:image/jpeg;base64,..."}} ]
    public static func makeChatBody(model: String,
                                    imageJPEGBase64: String,
                                    prompt: String) throws -> Data {
        let payload: [String: Any] = [
            "model": model,
            "messages": [
                [
                    "role": "user",
                    "content": [
                        ["type": "text", "text": prompt],
                        ["type": "image_url",
                         "image_url": ["url": dataURLPrefix + imageJPEGBase64]]
                    ]
                ]
            ],
            "stream": false
        ]
        return try JSONSerialization.data(withJSONObject: payload, options: [])
    }

    /// 解析 OpenAI 兼容响应：choices[0].message.content。
    /// 容错：content 可能是字符串（主流）或分段数组（个别网关）。
    public static func parseChatResponse(_ data: Data) -> String? {
        guard
            let root = try? JSONSerialization.jsonObject(with: data),
            let dict = root as? [String: Any],
            let choices = dict["choices"] as? [[String: Any]],
            let first = choices.first,
            let message = first["message"] as? [String: Any]
        else { return nil }

        if let text = message["content"] as? String {
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? nil : trimmed
        }
        // 分段数组：[{type:"text", text:"..."}, ...]
        if let segments = message["content"] as? [[String: Any]] {
            let joined = segments.compactMap { $0["text"] as? String }.joined()
            let trimmed = joined.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? nil : trimmed
        }
        return nil
    }
}

// MARK: - API Key 解析（env → Keychain → 本地临时文件）

/// 豆包 API Key 的三级解析器。依赖全部闭包注入，单测可完全离线验证优先级。
public struct VisionKeyResolver: Sendable {

    /// 环境变量读取（默认 ProcessInfo；测试注入字典）
    public var environment: @Sendable () -> [String: String]
    /// Keychain 读取（默认 SecItemCopyMatching；测试注入假数据）
    public var keychainReader: @Sendable () -> String?
    /// 本地临时文件读取（默认 ~/.dsh/.agent-plan-key.tmp；测试注入假数据）
    public var fileReader: @Sendable () -> String?

    public init(
        environment: @escaping @Sendable () -> [String: String] = { ProcessInfo.processInfo.environment },
        keychainReader: @escaping @Sendable () -> String? = { Self.readKeychain(service: Self.keychainService) },
        fileReader: @escaping @Sendable () -> String? = { Self.readTempKeyFile() }
    ) {
        self.environment = environment
        self.keychainReader = keychainReader
        self.fileReader = fileReader
    }

    /// Keychain service 名（任务约定：ark-agent-plan）
    public static let keychainService = "ark-agent-plan"
    /// 环境变量名（任务约定：ARKCLI_AGENT_PLAN_API_KEY）
    public static let envVarName = "ARKCLI_AGENT_PLAN_API_KEY"
    /// 本地联调临时文件（0600 权限，可能已被清理 —— 读不到就静默降级）
    public static let tempKeyFilePath = "/Users/jindy/.dsh/.agent-plan-key.tmp"

    /// 按优先级解析 key：env → Keychain → 临时文件。绝不打印 key 内容。
    public func resolve() -> String? {
        if let value = environment()[Self.envVarName]?
            .trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty {
            return value
        }
        if let value = keychainReader()?
            .trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty {
            return value
        }
        if let value = fileReader()?
            .trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty {
            return value
        }
        return nil
    }

    /// macOS Keychain generic password 读取
    public static func readKeychain(service: String) -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        guard status == errSecSuccess, let data = item as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    /// 本地临时文件读取（联调兜底；文件可能不存在 → nil）
    public static func readTempKeyFile() -> String? {
        guard let data = FileManager.default.contents(atPath: tempKeyFilePath) else { return nil }
        return String(data: data, encoding: .utf8)
    }
}

// MARK: - 图像压缩（JPEG 分级压缩至目标上限）

/// 把任意 CGImage 分级压缩为 ≤ maxBytes 的 JPEG。
/// 策略：先限制最大边长，再按质量阶梯逐级下降。
public enum ImageCompressor {

    /// 质量阶梯（0.9 起步保证清晰度，0.25 兜底）
    public static let qualityLadder: [CGFloat] = [0.9, 0.7, 0.5, 0.35, 0.25]

    /// 压缩到 ≤ maxBytes；全部阶梯用尽仍超标则返回最后一次结果（调用方决定取舍）。
    public static func jpegData(from image: CGImage,
                                maxBytes: Int = 1_500_000,
                                maxDimension: CGFloat = 2048) -> Data? {
        var bitmap = image
        // 最大边长缩放（保持纵横比），降低后续压缩压力
        let maxSide = max(image.width, image.height)
        if maxSide > Int(maxDimension) {
            let scale = maxDimension / CGFloat(maxSide)
            let newW = Int(CGFloat(image.width) * scale)
            let newH = Int(CGFloat(image.height) * scale)
            if let resized = resize(image, to: CGSize(width: max(newW, 1), height: max(newH, 1))) {
                bitmap = resized
            }
        }
        var lastData: Data?
        for quality in qualityLadder {
            guard let data = encodeJPEG(bitmap, quality: quality) else { return lastData }
            if data.count <= maxBytes { return data }
            lastData = data
        }
        return lastData
    }

    /// CGImage → JPEG 编码（NSBitmapImageRep；CGImage 无原生 jpeg API）
    static func encodeJPEG(_ image: CGImage, quality: CGFloat) -> Data? {
        let rep = NSBitmapImageRep(cgImage: image)
        rep.size = NSSize(width: image.width, height: image.height)
        return rep.representation(using: .jpeg,
                                  properties: [.compressionFactor: quality])
    }

    /// CGImage 等比缩放（纯 CoreGraphics，无第三方依赖）
    static func resize(_ image: CGImage, to size: CGSize) -> CGImage? {
        let colorSpace = image.colorSpace ?? CGColorSpaceCreateDeviceRGB()
        guard let context = CGContext(
            data: nil,
            width: Int(size.width),
            height: Int(size.height),
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(origin: .zero, size: size))
        return context.makeImage()
    }
}

// MARK: - 豆包 Vision 客户端（主源）

/// 豆包（火山方舟）OpenAI 兼容 chat/completions 客户端。
/// 超时 10s；401/网络失败/超时都会抛错，由协调器降级到 Ollama。
public struct DoubaoVisionClient: VisionRecognizing {

    public let providerName = "豆包"
    /// 任务约定的模型 ID
    public static let defaultModel = "doubao-seed-2-1-lite-260915"
    /// 任务约定的 API 端点
    public static let defaultEndpoint = "https://ark.cn-beijing.volces.com/api/v3/chat/completions"
    /// 超时 10s（任务约定）
    public static let requestTimeout: TimeInterval = 10

    private let endpoint: String
    private let model: String
    private let keyResolver: VisionKeyResolver
    private let session: URLSession

    public init(endpoint: String = DoubaoVisionClient.defaultEndpoint,
                model: String = DoubaoVisionClient.defaultModel,
                keyResolver: VisionKeyResolver = VisionKeyResolver(),
                session: URLSession = .shared) {
        self.endpoint = endpoint
        self.model = model
        self.keyResolver = keyResolver
        self.session = session
    }

    public func recognize(imageJPEG: Data, prompt: String) async throws -> String {
        // key 缺失 → 直接失败，协调器会降级到 Ollama
        guard let key = keyResolver.resolve() else { throw VisionError.missingAPIKey }
        return try await Self.post(urlString: endpoint,
                                   model: model,
                                   bearerKey: key,
                                   imageJPEG: imageJPEG,
                                   prompt: prompt,
                                   session: session)
    }

    /// 共享的 OpenAI 兼容 POST（豆包与 Ollama 复用；静态便于单测构造）
    static func post(urlString: String,
                     model: String,
                     bearerKey: String?,
                     imageJPEG: Data,
                     prompt: String,
                     session: URLSession) async throws -> String {
        guard let url = URL(string: urlString) else {
            throw VisionError.network("无效端点 URL")
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = requestTimeout
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let bearerKey { request.setValue("Bearer \(bearerKey)", forHTTPHeaderField: "Authorization") }

        request.httpBody = try VisionRequestBuilder.makeChatBody(
            model: model,
            imageJPEGBase64: imageJPEG.base64EncodedString(),
            prompt: prompt
        )

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            throw VisionError.network(error.localizedDescription)
        }
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else {
            throw VisionError.http(status: status)
        }
        guard let text = VisionRequestBuilder.parseChatResponse(data) else {
            throw VisionError.emptyResponse
        }
        return text
    }
}

// MARK: - Ollama Vision 客户端（回落源）

/// 本地 Ollama（OpenAI 兼容端点）。无需鉴权；服务未启动时连接失败即抛错。
public struct OllamaVisionClient: VisionRecognizing {

    public let providerName = "Ollama"
    /// 任务约定的本地模型
    public static let defaultModel = "qwen2.5vl:3b"
    /// 任务约定的本地端点
    public static let defaultEndpoint = "http://127.0.0.1:11434/v1/chat/completions"

    private let endpoint: String
    private let model: String
    private let session: URLSession

    public init(endpoint: String = OllamaVisionClient.defaultEndpoint,
                model: String = OllamaVisionClient.defaultModel,
                session: URLSession = .shared) {
        self.endpoint = endpoint
        self.model = model
        self.session = session
    }

    public func recognize(imageJPEG: Data, prompt: String) async throws -> String {
        try await DoubaoVisionClient.post(urlString: endpoint,
                                          model: model,
                                          bearerKey: nil,
                                          imageJPEG: imageJPEG,
                                          prompt: prompt,
                                          session: session)
    }
}

// MARK: - 降级协调器

/// 依次尝试 provider 列表，第一个成功的结果直接返回；
/// 全部失败时抛出最后一个错误（UI 显示「识别服务不可用」）。
public struct VisionCoordinator: VisionRecognizing {

    public let providerName: String
    private let providers: [VisionRecognizing]

    /// 默认链：豆包 → Ollama
    public init(providers: [VisionRecognizing] = [DoubaoVisionClient(), OllamaVisionClient()]) {
        self.providers = providers
        self.providerName = providers.map(\.providerName).joined(separator: "→")
    }

    public func recognize(imageJPEG: Data, prompt: String) async throws -> String {
        var lastError: Error?
        for provider in providers {
            do {
                return try await provider.recognize(imageJPEG: imageJPEG, prompt: prompt)
            } catch {
                lastError = error
                // 记录降级事件，但绝不输出任何敏感内容
                NSLog("[NotchIsle] 识别降级：\(provider.providerName) 失败，尝试下一源")
            }
        }
        throw lastError ?? VisionError.emptyResponse
    }
}
