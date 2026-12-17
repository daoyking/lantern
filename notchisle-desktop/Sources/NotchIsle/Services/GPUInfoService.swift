// GPUInfoService.swift — 读取真实 GPU 型号，诚实处理「无公开利用率 API」。
//
// macOS 没有公开的 GPU 利用率接口。我们只做能真实做到的事：从 sysctl /
// system_profiler 读出机型与 GPU 型号，展示给用户，并明确说明没有实时占用率。
// 解析逻辑抽成纯函数以便单元测试，I/O 与缓存分离。

import Foundation

struct GPUInfo {
    let chipName: String
    let vendor: String
    let source: String

    var displayName: String {
        chipName.isEmpty ? "未识别到 GPU" : chipName
    }
}

enum GPUInfoParser {

    /// 从 `system_profiler SPDisplaysDataType` 文本中抽取芯片型号。
    /// 典型行：`Chipset Model: Apple M3 Pro` / `      Vendor: Apple (0x106b)`。
    static func parse(systemProfilerText: String) -> GPUInfo? {
        var chip = ""
        var vendor = ""
        for rawLine in systemProfilerText.split(separator: "\n") {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("Chipset Model:") {
                let value = line.dropFirst("Chipset Model:".count)
                    .trimmingCharacters(in: .whitespaces)
                if !value.isEmpty, chip.isEmpty { chip = value }
            } else if line.hasPrefix("Vendor:") {
                let value = line.dropFirst("Vendor:".count)
                    .trimmingCharacters(in: .whitespaces)
                if !value.isEmpty, vendor.isEmpty { vendor = value }
            }
        }
        guard !chip.isEmpty else { return nil }
        return GPUInfo(chipName: chip, vendor: vendor, source: "system_profiler")
    }

    /// Apple Silicon 上 sysctl 的 `machdep.cpu.brand_string` 直接含芯片名，
    /// 作为 system_profiler 的廉价回落（后者首次运行较慢）。
    static func parse(brandString: String) -> GPUInfo? {
        let trimmed = brandString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        return GPUInfo(chipName: trimmed, vendor: "Apple", source: "sysctl")
    }
}

/// 带缓存的 GPU 型号读取器。旧的 `GPUInfoService` enum（ToolsServices.swift）
/// 只做一次性 system_profiler 查询；这里补充 sysctl 快速回落与 ObservableObject
/// 状态，供设置页按需接入。两者并存、职责不同。
final class GPUInfoReader: ObservableObject {

    static let shared = GPUInfoReader()

    @Published private(set) var info: GPUInfo?
    @Published private(set) var isLoading = false

    private init() {}

    /// 同步读取：先 sysctl（毫秒级），再必要时 system_profiler。
    /// 在设置页 .task 里后台调用，不阻塞主线程 UI。
    func load() {
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false }

        if let brand = Self.sysctlBrandString(), let parsed = GPUInfoParser.parse(brandString: brand) {
            // Apple Silicon 的 brand_string 已是芯片名（如 "Apple M3 Pro"）。
            info = parsed
            return
        }

        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/sbin/system_profiler")
        task.arguments = ["SPDisplaysDataType"]
        let pipe = Pipe()
        task.standardOutput = pipe
        task.standardError = Pipe()
        do {
            try task.run()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            task.waitUntilExit()
            let text = String(data: data, encoding: .utf8) ?? ""
            info = GPUInfoParser.parse(systemProfilerText: text)
        } catch {
            info = nil
        }
    }

    private static func sysctlBrandString() -> String? {
        var size = 0
        guard sysctlbyname("machdep.cpu.brand_string", nil, &size, nil, 0) == 0, size > 0 else {
            return nil
        }
        var buffer = [CChar](repeating: 0, count: size)
        guard sysctlbyname("machdep.cpu.brand_string", &buffer, &size, nil, 0) == 0 else {
            return nil
        }
        return String(cString: buffer)
    }
}
