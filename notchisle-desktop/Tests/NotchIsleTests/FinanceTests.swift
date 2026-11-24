// FinanceTests.swift — 行情小组件的离线单测
//
// 覆盖：
//  - TencentQuoteParser.decodeGB18030 用真实 GB18030 字节 fixture 解码中文
//  - 腾讯 v_sh600519 行格式字段解析（[3]现价 [4]昨收 [31]涨跌额 [32]涨跌幅 [33]高 [34]低）
//  - 无效行跳过（pv_none_match / 无价格 / 字段不足）
//  - FinanceSymbol 代码规范化与 URL 组装
//  - SparklineBuilder 归一化几何（正常序列 / 单点 / 空数组 / 极差为 0 / 非有限值）
//  - YahooChartParser fixture 锁定 chart 响应格式（当前环境不可达，格式回归保护）
//
// 零外部依赖、零网络。

import XCTest
@testable import NotchIsle

final class FinanceTests: XCTestCase {

    // MARK: - GB18030 解码

    /// 腾讯行情响应为 GB18030 编码。"贵州茅台" 的 GB18030 字节
    /// （B9 F3 D6 DD C3 A9 CC A8）必须还原为对应汉字，而非 UTF-8 乱码。
    func testDecodeGB18030RealChineseBytes() {
        let bytes: [UInt8] = [0xB9, 0xF3, 0xD6, 0xDD, 0xC3, 0xA9, 0xCC, 0xA8]
        XCTAssertEqual(TencentQuoteParser.decodeGB18030(Data(bytes)), "贵州茅台")
    }

    /// ASCII 与 GB18030 汉字混排（真实响应首字段是数字 1）
    func testDecodeGB18030MixedWithASCII() {
        let bytes: [UInt8] = [0x31, 0x7E, 0xB9, 0xF3, 0xD6, 0xDD] // "1~贵州"
        XCTAssertEqual(TencentQuoteParser.decodeGB18030(Data(bytes)), "1~贵州")
    }

    // MARK: - 腾讯字段解析

    /// 构造一行腾讯响应：40 个占位字段，可按 index 覆盖。
    /// 索引语义（实测锁定）：[1]名称 [3]现价 [4]昨收 [31]涨跌额 [32]涨跌幅 [33]最高 [34]最低
    private func tencentLine(symbol: String = "sh600519",
                             overrides: [Int: String] = [:]) -> String {
        var fields = (0..<40).map { _ in "0" }
        fields[1] = "贵州茅台"
        fields[2] = "600519"
        fields[3] = "1439.00"
        fields[4] = "1485.75"
        fields[31] = "-46.75"
        fields[32] = "-3.15"
        fields[33] = "1498.00"
        fields[34] = "1421.01"
        for (index, value) in overrides { fields[index] = value }
        return "v_\(symbol)=\"" + fields.joined(separator: "~") + "\";"
    }

    /// v_sh600519 行：字段 31=涨跌额 字段 32=涨跌幅，且能提取高低价
    func testTencentParseExtractsPriceFields() {
        let quotes = TencentQuoteParser.parse(text: tencentLine())
        XCTAssertEqual(quotes.count, 1)
        let quote = try! XCTUnwrap(quotes.first)
        XCTAssertEqual(quote.symbol, "sh600519")
        XCTAssertEqual(quote.name, "贵州茅台")
        XCTAssertEqual(quote.price, 1439.00, accuracy: 0.001)
        XCTAssertEqual(quote.prevClose, 1485.75, accuracy: 0.001)
        XCTAssertEqual(quote.change ?? 0, -46.75, accuracy: 0.001, "字段 31 = 涨跌额（nil→0 断言必败）")
        XCTAssertEqual(quote.changePercent ?? 0, -3.15, accuracy: 0.001, "字段 32 = 涨跌幅")
        XCTAssertEqual(quote.high ?? 0, 1498.00, accuracy: 0.001)
        XCTAssertEqual(quote.low ?? 0, 1421.01, accuracy: 0.001)
        XCTAssertEqual(quote.trend, .down)
    }

    /// chip 文本格式："600519 1439.00 -3.15%"（红涨绿跌着色的数据源）
    func testChipTextFormat() {
        let quote = try! XCTUnwrap(TencentQuoteParser.parse(text: tencentLine()).first)
        XCTAssertEqual(quote.chipText, "600519 1439.00 -3.15%")
    }

    /// 批量响应多行 + 无效行（v_pv_none_match）自动跳过
    func testTencentParseSkipsInvalidLines() {
        let text = """
        v_pv_none_match="1";
        \(tencentLine(symbol: "sh600519"))
        \(tencentLine(symbol: "hk00700", overrides: [1: "腾讯控股", 3: "388.40", 4: "391.00", 31: "-2.60", 32: "-0.66"]))
        v_sh999999="1~垃圾行~x~not-a-number~0~...";
        """
        let quotes = TencentQuoteParser.parse(text: text)
        XCTAssertEqual(quotes.count, 2, "无效行必须跳过，有效行必须保留")
        XCTAssertEqual(quotes[0].symbol, "sh600519")
        XCTAssertEqual(quotes[1].symbol, "hk00700")
        XCTAssertEqual(quotes[1].name, "腾讯控股")
        XCTAssertEqual(quotes[1].price, 388.40, accuracy: 0.001)
    }

    /// 字段 31 缺省（空串）→ 涨跌额回退为 现价-昨收
    func testTencentChangeFallsBackToPriceDiff() {
        let quotes = TencentQuoteParser.parse(text: tencentLine(overrides: [31: ""]))
        let quote = try! XCTUnwrap(quotes.first)
        XCTAssertEqual(quote.change ?? 0, 1439.00 - 1485.75, accuracy: 0.001)
    }

    /// 字段数不足 35 的行（极端截断）→ 整行跳过，不崩溃
    func testTencentParseSkipsTruncatedLines() {
        let quotes = TencentQuoteParser.parse(text: "v_sh600519=\"1~贵州茅台~600519~1439.00\";")
        XCTAssertTrue(quotes.isEmpty)
    }

    /// 完整响应的 GB18030 字节走 parse(Data:) 入口（真实链路：字节 → 解码 → 解析）
    func testTencentParseFromGB18030Bytes() {
        let text = tencentLine()
        let gb18030 = String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(
            CFStringEncoding(CFStringEncodings.GB_18030_2000.rawValue)))
        let data = text.data(using: gb18030)!
        let quotes = TencentQuoteParser.parse(data)
        XCTAssertEqual(quotes.count, 1)
        XCTAssertEqual(quotes.first?.name, "贵州茅台")
    }

    // MARK: - 代码规范化

    func testFinanceSymbolNormalize() {
        XCTAssertEqual(FinanceSymbol.normalize("600519"), "sh600519", "6 开头 → 沪")
        XCTAssertEqual(FinanceSymbol.normalize("900901"), "sh900901", "9 开头 → 沪")
        XCTAssertEqual(FinanceSymbol.normalize("000001"), "sz000001", "0 开头 → 深")
        XCTAssertEqual(FinanceSymbol.normalize("300750"), "sz300750", "3 开头 → 深")
        XCTAssertEqual(FinanceSymbol.normalize("00700"), "hk00700", "5 位数字 → 港股")
        XCTAssertEqual(FinanceSymbol.normalize("AAPL"), "usAAPL", "纯字母 → 美股")
        XCTAssertEqual(FinanceSymbol.normalize("  600519 "), "sh600519", "首尾空白可容忍")
        XCTAssertEqual(FinanceSymbol.normalize("SH600519"), "sh600519", "带前缀原样小写返回")
        XCTAssertNil(FinanceSymbol.normalize(""))
        XCTAssertNil(FinanceSymbol.normalize("   "))
        XCTAssertNil(FinanceSymbol.normalize("12ab"), "混合数字字母不是合法代码")
        XCTAssertNil(FinanceSymbol.normalize("1234567"), "7 位数字不匹配任何市场")
    }

    func testTencentURLBatchAndYahooURLGuard() {
        let url = try! XCTUnwrap(FinanceSymbol.tencentURL(for: ["600519", "AAPL", "无效代码"]))
        XCTAssertEqual(url.absoluteString, "https://qt.gtimg.cn/q=sh600519,usAAPL")
        XCTAssertNil(FinanceSymbol.tencentURL(for: ["无效代码"]))

        let yahoo = try! XCTUnwrap(FinanceSymbol.yahooURL(for: "AAPL"))
        XCTAssertEqual(yahoo.absoluteString,
                       "https://query1.finance.yahoo.com/v8/finance/chart/AAPL?range=1d&interval=5m")
        XCTAssertNil(FinanceSymbol.yahooURL(for: "600519"), "Yahoo 链路仅限美股")
    }

    // MARK: - SparklineBuilder 归一化

    /// 从 CGPath 提取 move/line 点序列（校验归一化几何）
    private func points(of path: CGPath?) -> [CGPoint] {
        guard let path else { return [] }
        var pts: [CGPoint] = []
        path.applyWithBlock { element in
            let el = element.pointee
            if el.type == .moveToPoint || el.type == .addLineToPoint {
                pts.append(el.points[0])
            }
        }
        return pts
    }

    /// 升序序列：首点在底部、末点在顶部、x 均分（含 inset）
    func testSparklineNormalizesAscendingSeries() {
        let path = SparklineBuilder.path(for: [10, 20, 30],
                                         in: CGSize(width: 100, height: 40))
        let pts = points(of: path)
        XCTAssertEqual(pts.count, 3)
        // x：2 / 50 / 98（usableW=96，step=48）
        XCTAssertEqual(pts[0].x, 2, accuracy: 0.01)
        XCTAssertEqual(pts[1].x, 50, accuracy: 0.01)
        XCTAssertEqual(pts[2].x, 98, accuracy: 0.01)
        // y：值小 → 底部（y 大），值大 → 顶部（y 小）；usableH=36
        XCTAssertEqual(pts[0].y, 38, accuracy: 0.01, "最小值映射到底部")
        XCTAssertEqual(pts[1].y, 20, accuracy: 0.01, "中值映射到中部")
        XCTAssertEqual(pts[2].y, 2, accuracy: 0.01, "最大值映射到顶部")
    }

    /// 极差为 0（横盘）：全部点落在垂直中线
    func testSparklineFlatSeriesUsesMidline() {
        let path = SparklineBuilder.path(for: [5, 5, 5, 5],
                                         in: CGSize(width: 100, height: 40))
        let pts = points(of: path)
        XCTAssertEqual(pts.count, 4)
        for pt in pts {
            XCTAssertEqual(pt.y, 20, accuracy: 0.01, "极差为 0 → 中线 \(2 + 36.0 / 2)")
        }
    }

    /// 不足 2 个有效点 → nil 不画（空数组 / 单点 / 非有限值过滤后不足）
    func testSparklineRejectsTooFewPoints() {
        XCTAssertNil(SparklineBuilder.path(for: [], in: CGSize(width: 100, height: 40)))
        XCTAssertNil(SparklineBuilder.path(for: [7], in: CGSize(width: 100, height: 40)))
        XCTAssertNil(SparklineBuilder.path(for: [7, .nan], in: CGSize(width: 100, height: 40)),
                     "NaN 过滤后只剩 1 点 → nil")
        XCTAssertNil(SparklineBuilder.path(for: [1, 2, 3], in: CGSize(width: 4, height: 40)),
                     "画布宽 ≤ 2×inset → nil")
    }

    /// 无穷大被过滤，其余点仍可画
    func testSparklineFiltersNonFiniteValues() {
        let path = SparklineBuilder.path(for: [1, .infinity, 2],
                                         in: CGSize(width: 100, height: 40))
        XCTAssertEqual(points(of: path).count, 2, "过滤 .infinity 后剩两点")
    }

    // MARK: - Yahoo Chart fixture（格式锁定；当前环境 403/429 不可达）

    /// chart 响应：meta.regularMarketPrice + chartPreviousClose + close 序列含 null 缺口
    func testYahooChartParserFixtureWithNullGaps() throws {
        let json = """
        {"chart":{"result":[{"meta":{"regularMarketPrice":231.45,"chartPreviousClose":229.10},
        "indicators":{"quote":[{"close":[230.1,null,231.2,null,null]}]}}],"error":null}}
        """
        let chart = try XCTUnwrap(YahooChartParser.parse(Data(json.utf8)))
        XCTAssertEqual(chart.price ?? 0, 231.45, accuracy: 0.001)
        XCTAssertEqual(chart.prevClose ?? 0, 229.10, accuracy: 0.001)
        XCTAssertEqual(chart.series.count, 5, "null 缺口保留原位")
        XCTAssertEqual(chart.compactSeries, [230.1, 231.2], "compactSeries 去除 null")
    }

    /// 字符串数字与 previousClose 别名（previousClose 兜底 chartPreviousClose）
    func testYahooChartParserTolerantNumberAndAlias() throws {
        let json = """
        {"chart":{"result":[{"meta":{"regularMarketPrice":"42.5","previousClose":"41.0"},
        "indicators":{"quote":[{"close":[]}]} }]}}
        """
        let chart = try XCTUnwrap(YahooChartParser.parse(Data(json.utf8)))
        XCTAssertEqual(chart.price ?? 0, 42.5, accuracy: 0.001)
        XCTAssertEqual(chart.prevClose ?? 0, 41.0, accuracy: 0.001)
        XCTAssertTrue(chart.compactSeries.isEmpty)
        XCTAssertNil(YahooChartParser.parse(Data("garbage".utf8)))
    }
}

/// XCTUnwrap 在非 throws 测试方法中不可用；此扩展换用 try! 场景的简化包装。
private extension XCTestCase {
    func XCTUnwrap<T>(_ value: T?, file: StaticString = #file, line: UInt = #line) throws -> T {
        guard let value else {
            XCTFail("值为 nil", file: file, line: line)
            throw NSError(domain: "FinanceTests.unwrap", code: 0)
        }
        return value
    }
}
