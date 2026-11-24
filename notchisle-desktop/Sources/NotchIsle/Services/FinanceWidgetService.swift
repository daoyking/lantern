// FinanceWidgetService.swift — 灵动岛行情小组件
//
// 数据源（实测结论）：
//   主源 腾讯行情（GB18030 编码！必须显式解码）
//     A股 https://qt.gtimg.cn/q=sh600519    港股 hk00700    美股 usAAPL（不带 .OQ/.N 后缀）
//     响应形如 v_sh600519="1~贵州茅台~600519~1439.00~1485.75~...~字段31=涨跌额~字段32=涨跌幅%..."
//   辅助 Yahoo Chart（当前网络环境实测 403/429 不可达——代码保留，fixture 单测锁定格式；
//     运行时美股现价由腾讯 us 前缀覆盖，Yahoo 失败不影响主功能）
//
// 展示语义：
//   * 红涨绿跌（中国大陆习惯）；sparkline 用 CGPath 自绘，无数据不画。
//   * 自选清单持久化 UserDefaults（key notchisle.finance.watchlist，
//     默认 ["sh600519", "AAPL"]）。
//   * 30s 轮询，可暂停（isPaused）。

import Foundation
import CoreGraphics
import Combine

// MARK: - 数据模型

/// 单只证券报价（腾讯解析后归一模型）
public struct StockQuote: Equatable, Identifiable, Codable, Sendable {
    public var symbol: String      // 规范化代码：sh600519 / sz000001 / hk00700 / usAAPL
    public var name: String
    public var price: Double
    public var prevClose: Double
    public var change: Double      // 涨跌额
    public var changePercent: Double // 涨跌幅（百分比数值，如 -3.15 表示 -3.15%）
    public var high: Double?
    public var low: Double?

    public var id: String { symbol }

    public init(symbol: String, name: String, price: Double, prevClose: Double,
                change: Double, changePercent: Double, high: Double?, low: Double?) {
        self.symbol = symbol
        self.name = name
        self.price = price
        self.prevClose = prevClose
        self.change = change
        self.changePercent = changePercent
        self.high = high
        self.low = low
    }

    /// chip 文本：如 "600519 1439.00 -3.15%"
    public var chipText: String {
        let code = String(symbol.dropFirst(2))
        return "\(code) \(String(format: "%.2f", price)) \(String(format: "%+.2f%%", changePercent))"
    }

    /// 涨跌方向（用于红涨绿跌着色）
    public var trend: Trend {
        if changePercent > 0 { return .up }
        if changePercent < 0 { return .down }
        return .flat
    }

    public enum Trend: String, Sendable { case up, down, flat }
}

// MARK: - 代码规范化（纯函数）

public enum FinanceSymbol {

    /// 把用户输入规范化为腾讯代码：
    ///   "600519" → "sh600519"（6/9 开头→沪，0/2/3 开头→深）
    ///   "00700"  → "hk00700"（5 位数字→港股）
    ///   "AAPL"   → "usAAPL"（纯字母→美股）
    ///   已带 sh/sz/hk/us 前缀 → 原样小写返回
    public static func normalize(_ raw: String) -> String? {
        let s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty else { return nil }
        let lower = s.lowercased()
        // 已带市场前缀（前缀小写，代码主体字母大写：SH600519 → sh600519）
        for prefix in ["sh", "sz", "hk", "us"] where lower.hasPrefix(prefix) {
            // 前缀后必须还有代码主体
            let body = String(s.dropFirst(prefix.count))
            if !body.isEmpty { return "\(prefix)\(body.uppercased())" }
        }
        // 6 位数字：A股（6 开头沪；0/2/3 开头深）
        if s.count == 6, s.allSatisfy(\.isNumber) {
            return s.hasPrefix("6") || s.hasPrefix("9") ? "sh\(s)" : "sz\(s)"
        }
        // 5 位数字：港股
        if s.count == 5, s.allSatisfy(\.isNumber) {
            return "hk\(s)"
        }
        // 纯 ASCII 字母：美股（CJK 等非 ASCII 字母不是合法代码）
        if s.allSatisfy({ $0.isASCII && $0.isLetter }) {
            return "us\(s.uppercased())"
        }
        return nil
    }

    /// 组装腾讯批量查询 URL
    public static func tencentURL(for symbols: [String]) -> URL? {
        let codes = symbols.compactMap { normalize($0) }
        guard !codes.isEmpty else { return nil }
        return URL(string: "https://qt.gtimg.cn/q=\(codes.joined(separator: ","))")
    }

    /// Yahoo Chart URL（仅美股；当前环境不可达，保留辅助链路）
    public static func yahooURL(for symbol: String) -> URL? {
        let normalized = normalize(symbol) ?? symbol
        guard normalized.hasPrefix("us") else { return nil }
        let ticker = String(normalized.dropFirst(2)).uppercased()
        return URL(string: "https://query1.finance.yahoo.com/v8/finance/chart/\(ticker)?range=1d&interval=5m")
    }
}

// MARK: - 腾讯行情解析器（纯函数）

public enum TencentQuoteParser {

    /// GB18030 解码 helper（腾讯响应为 GB18030；UTF-8 兜底防极端字符）
    public static func decodeGB18030(_ data: Data) -> String {
        // CFStringEncodings.GB_18030_2000 → NSStringEncoding
        let nsEncoding = CFStringConvertEncodingToNSStringEncoding(
            UInt32(CFStringEncodings.GB_18030_2000.rawValue)
        )
        if let decoded = String(data: data, encoding: String.Encoding(rawValue: nsEncoding)) {
            return decoded
        }
        return String(decoding: data, as: UTF8.self)
    }

    /// 解析 qt.gtimg.cn 批量响应 → 报价数组。
    /// 行格式：v_sh600519="1~贵州茅台~600519~1439.00~1485.75~...";
    /// 无效行（如 v_pv_none_match="1"）自动跳过。
    public static func parse(_ data: Data) -> [StockQuote] {
        parse(text: decodeGB18030(data))
    }

    /// 文本版解析（单测可直接喂字符串）
    public static func parse(text: String) -> [StockQuote] {
        var quotes: [StockQuote] = []
        // 按分号拆行（响应以 ";\n" 分隔；多行文本的行首换行/缩进需先去掉）
        for line in text.split(separator: ";") {
            let lineStr = String(line).trimmingCharacters(in: .whitespacesAndNewlines)
            guard let eqRange = lineStr.range(of: "=\"") else { continue }
            let symbol = String(lineStr[lineStr.startIndex..<eqRange.lowerBound])
                .replacingOccurrences(of: "v_", with: "")
            guard !symbol.isEmpty, symbol != "pv_none_match" else { continue }
            let inner = String(lineStr[eqRange.upperBound...])
                .replacingOccurrences(of: "\"", with: "")
            // 保留空字段：字段 31 缺省为空串时不能让索引 32+ 前移
            let fields = inner.split(separator: "~", omittingEmptySubsequences: false).map(String.init)
            guard let q = parseFields(symbol: symbol, fields: fields) else { continue }
            quotes.append(q)
        }
        return quotes
    }

    /// 字段布局（实测锁定）：
    ///   [1]=名称 [3]=现价 [4]=昨收 [31]=涨跌额 [32]=涨跌幅% [33]=最高 [34]=最低
    static func parseFields(symbol: String, fields: [String]) -> StockQuote? {
        guard fields.count > 34 else { return nil }
        let name = fields[1]
        guard let price = Double(fields[3]),
              let prevClose = Double(fields[4])
        else { return nil }
        let change = Double(fields[31]) ?? (price - prevClose)
        let changePercent = Double(fields[32]) ?? 0
        let high = Double(fields[33])
        let low = Double(fields[34])
        return StockQuote(symbol: symbol,
                          name: name,
                          price: price,
                          prevClose: prevClose,
                          change: change,
                          changePercent: changePercent,
                          high: high,
                          low: low)
    }
}

// MARK: - Yahoo Chart 解析器（纯函数；辅助链路）

public enum YahooChartParser {

    /// chart 响应解析产物：现价 + 前收盘 + 分时收盘序列（sparkline 用）
    public struct ChartResult: Equatable, Sendable {
        public let price: Double
        public let prevClose: Double?
        /// indicators.quote[0].close 序列（含 null 缺口，保留原位）
        public let series: [Double?]

        public init(price: Double, prevClose: Double?, series: [Double?]) {
            self.price = price
            self.prevClose = prevClose
            self.series = series
        }

        /// 去掉 null 的收盘序列（sparkline 数据；可能为空）
        public var compactSeries: [Double] {
            series.compactMap { $0 }
        }
    }

    /// 解析 query1.finance.yahoo.com/v8/finance/chart/<TICKER> 响应。
    public static func parse(_ data: Data) -> ChartResult? {
        guard let root = try? JSONSerialization.jsonObject(with: data),
              let dict = root as? [String: Any],
              let chart = dict["chart"] as? [String: Any],
              let results = chart["result"] as? [[String: Any]],
              let result = results.first
        else { return nil }

        guard let meta = result["meta"] as? [String: Any],
              let price = number(meta["regularMarketPrice"])
        else { return nil }

        let prevClose = number(meta["chartPreviousClose"]) ?? number(meta["previousClose"])

        var series: [Double?] = []
        if let indicators = result["indicators"] as? [String: Any],
           let quotes = indicators["quote"] as? [[String: Any]],
           let firstQuote = quotes.first,
           let closes = firstQuote["close"] as? [Any?] {
            series = closes.map { $0.flatMap { number($0) } }
        }
        return ChartResult(price: price, prevClose: prevClose, series: series)
    }

    /// NSNumber/Double 宽容取数
    static func number(_ any: Any?) -> Double? {
        if let d = any as? Double { return d }
        if let n = any as? NSNumber { return n.doubleValue }
        if let s = any as? String { return Double(s) }
        return nil
    }
}

// MARK: - sparkline 路径（纯几何，供 SwiftUI Canvas/Path 使用）

public enum SparklineBuilder {

    /// 收盘序列 → 归一化 CGPath（x 均分，y 按最小/最大缩放；不足 2 点返回 nil 不画）。
    public static func path(for values: [Double],
                            in size: CGSize,
                            inset: CGFloat = 2) -> CGPath? {
        let compact = values.filter { $0.isFinite }
        guard compact.count >= 2, size.width > inset * 2, size.height > inset * 2 else { return nil }
        let minV = compact.min()!
        let maxV = compact.max()!
        let span = maxV - minV
        let usableW = size.width - inset * 2
        let usableH = size.height - inset * 2
        let step = usableW / CGFloat(compact.count - 1)

        let path = CGMutablePath()
        for (index, value) in compact.enumerated() {
            let x = inset + CGFloat(index) * step
            // y 轴翻转：数值大 → 屏幕上方
            let y = span == 0
                ? inset + usableH / 2
                : inset + usableH * (1 - CGFloat((value - minV) / span))
            if index == 0 { path.move(to: CGPoint(x: x, y: y)) }
            else { path.addLine(to: CGPoint(x: x, y: y)) }
        }
        return path
    }
}

// MARK: - 服务

/// 行情小组件服务：BaseFeatureService 模式（toggle → start/stop），
/// 30s 轮询，可暂停（isPaused 暂停时不发请求、不清数据）。
public final class FinanceWidgetService: ObservableObject, FeatureService {

    public static var shared = FinanceWidgetService()

    // FeatureService conformance（toggle 生命周期 → setRunning）
    public var isEnabled: Bool { timer != nil }
    public func start() throws { setRunning(true) }
    public func stop() throws { setRunning(false) }

    public let feature = AppFeature.financeWidget

    /// 网络抓取闭包（默认 URLSession；测试注入 stub）
    public typealias Fetcher = @Sendable (URL) async throws -> Data

    /// 默认自选：茅台 + 苹果（任务约定）
    public static let defaultWatchlist = ["sh600519", "AAPL"]

    /// 自选清单（持久化；元素为用户原始输入，展示时再规范化）
    @Published public var watchlist: [String] {
        didSet { saveWatchlist() }
    }
    /// 当前报价（symbol → quote）
    @Published public private(set) var quotes: [StockQuote] = []
    /// 分时走势缓存（symbol → 收盘序列；腾讯无历史序列，仅 Yahoo 美股可得）
    @Published public private(set) var sparklines: [String: [Double]] = [:]
    /// 暂停轮询（暂停时不请求）
    @Published public var isPaused = false
    @Published public private(set) var lastUpdated: Date?

    private var timer: Timer?
    private let fetcher: Fetcher
    private let refreshInterval: TimeInterval
    private let defaults: UserDefaults

    public init(fetcher: @escaping Fetcher = { url in
        let (data, _) = try await URLSession.shared.data(from: url)
        return data
    },
                refreshInterval: TimeInterval = 30,
                defaults: UserDefaults = .standard) {
        self.fetcher = fetcher
        self.refreshInterval = refreshInterval
        self.defaults = defaults

        // 自选清单持久化读取（JSON 数组；缺省用默认值）
        if let raw = defaults.string(forKey: DefaultsKey.financeWatchlist.rawValue),
           let decoded = try? JSONDecoder().decode([String].self, from: Data(raw.utf8)),
           !decoded.isEmpty {
            self.watchlist = decoded
        } else {
            self.watchlist = Self.defaultWatchlist
        }
    }

    // MARK: 生命周期

    /// 幂等启动；isPaused=true 时定时器空转（不请求）。
    public func setRunning(_ running: Bool) {
        if running {
            guard timer == nil else { return }
            timer = Timer.scheduledTimer(withTimeInterval: refreshInterval, repeats: true) { [weak self] _ in
                self?.refresh()
            }
            refresh()
        } else {
            timer?.invalidate()
            timer = nil
            quotes = []
            sparklines = [:]
        }
    }

    // MARK: 抓取

    /// 单次刷新：腾讯批量拉全部自选（A/港/美一个请求）；美股再尝试 Yahoo 拿分时序列。
    public func refresh() {
        guard !isPaused else { return }
        let symbols = watchlist
        let fetch = fetcher
        Task { [weak self] in
            // ① 腾讯批量（主源；单请求覆盖全市场）
            if let url = FinanceSymbol.tencentURL(for: symbols) {
                if let data = try? await fetch(url) {
                    let parsed = TencentQuoteParser.parse(data)
                    await MainActor.run { [weak self] in
                        self?.quotes = parsed
                        self?.lastUpdated = Date()
                    }
                }
            }
            // ② Yahoo 辅助：仅美股拿分时序列；失败静默（不影响现价）
            for symbol in symbols {
                guard let url = FinanceSymbol.yahooURL(for: symbol) else { continue }
                if let data = try? await fetch(url),
                   let chart = YahooChartParser.parse(data),
                   !chart.compactSeries.isEmpty {
                    await MainActor.run { [weak self] in
                        self?.sparklines[symbol] = chart.compactSeries
                    }
                }
            }
        }
    }

    /// 自选增删（规范化后写入；重复添加忽略）
    public func add(_ raw: String) {
        guard let normalized = FinanceSymbol.normalize(raw) else { return }
        let canonical = watchlist.first { FinanceSymbol.normalize($0) == normalized }
        if canonical == nil { watchlist.append(raw.trimmingCharacters(in: .whitespacesAndNewlines)) }
    }

    public func remove(_ raw: String) {
        watchlist.removeAll { $0 == raw }
    }

    private func saveWatchlist() {
        guard let data = try? JSONEncoder().encode(watchlist) else { return }
        defaults.set(String(data: data, encoding: .utf8), forKey: DefaultsKey.financeWatchlist.rawValue)
    }
}
