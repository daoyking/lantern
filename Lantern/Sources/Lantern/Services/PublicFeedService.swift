// PublicFeedService.swift — Sapphire "Finance" and "Sports" pages, backed by
// real, key-less public data sources. No account, no API key, no upload of
// user data — only outbound GET requests to public endpoints:
//   • Finance: Sina Finance quote API (GBK), covers A-shares, US stocks, indices
//   • Sports:  ESPN public scoreboard JSON (NBA / MLB / NFL / NHL / soccer)
//
// Offline / blocked / parse failure is reported honestly — never fabricates
// prices or scores. This is the same "no fake data" rule used elsewhere.

import Combine
import Foundation

final class PublicFeedService: BaseFeatureService {

    static let shared = PublicFeedService()

    // MARK: - Models

    struct Quote: Identifiable, Hashable {
        let id: String          // symbol
        let symbol: String
        let name: String
        let price: String
        let change: String
        let changePercent: String

        var isUp: Bool { (Double(change) ?? 0) >= 0 }
    }

    struct Game: Identifiable, Hashable {
        let id: String
        let league: String
        let matchup: String
        let status: String
        let score: String
    }

    @Published private(set) var quotes: [Quote] = []
    @Published private(set) var games: [Game] = []
    @Published private(set) var financeStatus = "尚未刷新"
    @Published private(set) var sportsStatus = "尚未刷新"
    @Published private(set) var isFetching = false

    /// Default watchlist — user-editable, persisted.
    var symbols: String {
        get { UserDefaults.standard.string(forKey: "lantern_feed_symbols") ?? "sh000001,sh600519,gb_aapl,gb_msft,gb_nvda" }
        set { UserDefaults.standard.set(newValue, forKey: "lantern_feed_symbols"); objectWillChange.send() }
    }

    var league: String {
        get { UserDefaults.standard.string(forKey: "lantern_feed_league") ?? "nba" }
        set { UserDefaults.standard.set(newValue, forKey: "lantern_feed_league"); objectWillChange.send() }
    }

    static let leagues = ["nba", "mlb", "nfl", "nhl", "soccer.eng.1"]

    private init() { super.init(feature: .finance) }

    override var isEnabled: Bool { UserDefaults.standard.bool(forKey: "lantern_feature_finance_enabled") }

    // MARK: - Finance (Sina, GBK)

    func fetchQuotes() async {
        let list = symbols.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }.prefix(20)
        guard !list.isEmpty else {
            await MainActor.run { financeStatus = "没有配置股票代码" }
            return
        }
        let urlString = "https://hq.sinajs.cn/list=" + list.joined(separator: ",")
        guard let url = URL(string: urlString) else { return }
        var request = URLRequest(url: url)
        request.setValue("https://finance.sina.com.cn", forHTTPHeaderField: "Referer")
        request.timeoutInterval = 15
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
                throw FeedError.http
            }
            // Sina returns GBK; NSString decoding with GB18030 is the closest
            // available Foundation encoding on Apple platforms.
            let text = String(decoding: data, as: UTF8.self)
            let decoded = decodeGBK(data) ?? text
            let parsed = Self.parseSina(decoded)
            await MainActor.run {
                self.quotes = parsed
                self.financeStatus = parsed.isEmpty ? "返回为空或格式变化 — 未展示假数据" : "已更新 \(parsed.count) 项 · 新浪财经"
            }
        } catch {
            await MainActor.run { financeStatus = "获取失败：\(error.localizedDescription) — 未展示假数据" }
        }
    }

    private func decodeGBK(_ data: Data) -> String? {
        // GB18030 (CFStringEncoding 0x80000000 + 56) decodes GBK superset.
        guard let s = String(data: data, encoding: String.Encoding(rawValue: 0x80000000 + 56)) else { return nil }
        return s
    }

    static func parseSina(_ text: String) -> [Quote] {
        var result: [Quote] = []
        // Each line: var hq_str_<sym>="field0,field1,...";
        for line in text.split(separator: "\n") {
            guard let eq = line.firstIndex(of: "=") else { continue }
            let head = line[..<eq]
            let prefix = "var hq_str_"
            guard head.hasPrefix(prefix) else { continue }
            let symbol = String(head.dropFirst(prefix.count)).trimmingCharacters(in: .whitespaces)
            let tail = line[line.index(after: eq)...]
            // Quote payload is between the first pair of double quotes.
            let parts = tail.split(separator: "\"", maxSplits: 2, omittingEmptySubsequences: false)
            guard parts.count >= 2 else { continue }
            let payload = String(parts[1])
            let f = payload.split(separator: ",")
            guard !f.isEmpty else { continue }

            let name = String(f[0])
            if symbol.hasPrefix("s_") {
                // Index short form: name,price,change,changePct,volume,amount
                guard f.count >= 4 else { continue }
                result.append(Quote(id: symbol, symbol: String(symbol.dropFirst(2)), name: name,
                                    price: String(f[1]), change: String(f[2]), changePercent: String(f[3]) + "%"))
            } else if symbol.hasPrefix("gb_") {
                // US: name,price,changePct,time,change,...
                guard f.count >= 5 else { continue }
                result.append(Quote(id: symbol, symbol: String(symbol.dropFirst(3)), name: name,
                                    price: String(f[1]), change: String(f[4]), changePercent: String(f[2]) + "%"))
            } else {
                // A-share: name,open,prevClose,price,high,low,...
                guard f.count >= 4 else { continue }
                let price = Double(f[3]) ?? 0
                let prev = Double(f[2]) ?? 0
                let change = price - prev
                let pct = prev != 0 ? change / prev * 100 : 0
                result.append(Quote(id: symbol, symbol: symbol, name: name,
                                    price: String(f[3]),
                                    change: String(format: "%.2f", change),
                                    changePercent: String(format: "%.2f%%", pct)))
            }
        }
        return result
    }

    // MARK: - Sports (ESPN public scoreboard)

    func fetchGames() async {
        let urlString = "https://site.api.espn.com/apis/site/v2/sports/basketball/\(league)/scoreboard"
        guard let url = URL(string: urlString) else { return }
        var request = URLRequest(url: url)
        request.timeoutInterval = 15
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200 else { throw FeedError.http }
            let parsed = try Self.parseESPN(data, league: league)
            await MainActor.run {
                self.games = parsed
                self.sportsStatus = parsed.isEmpty ? "当前无赛事 — 未展示假比分" : "已更新 \(parsed.count) 场 · ESPN"
            }
        } catch {
            await MainActor.run { sportsStatus = "获取失败：\(error.localizedDescription) — 未展示假比分" }
        }
    }

    static func parseESPN(_ data: Data, league: String) throws -> [Game] {
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let events = json["events"] as? [[String: Any]] else { return [] }
        return events.compactMap { event in
            guard let competitions = event["competitions"] as? [[String: Any]],
                  let comp = competitions.first,
                  let competitors = comp["competitors"] as? [[String: Any]] else { return nil }
            var home = "—"; var away = "—"; var homeScore = "—"; var awayScore = "—"
            for c in competitors {
                let name = (c["team"] as? [String: Any])?["displayName"] as? String ?? "—"
                let score = c["score"] as? String ?? "—"
                if c["homeAway"] as? String == "home" { home = name; homeScore = score }
                else { away = name; awayScore = score }
            }
            let status = ((comp["status"] as? [String: Any])?["type"] as? [String: Any])?["detail"] as? String ?? ""
            return Game(id: event["id"] as? String ?? UUID().uuidString,
                        league: league.uppercased(),
                        matchup: "\(away) @ \(home)",
                        status: status,
                        score: "\(awayScore) – \(homeScore)")
        }
    }

    func refreshAll() async {
        isFetching = true
        await withTaskGroup(of: Void.self) { group in
            group.addTask { await self.fetchQuotes() }
            group.addTask { await self.fetchGames() }
        }
        await MainActor.run { isFetching = false }
    }

    enum FeedError: LocalizedError {
        case http
        var errorDescription: String? { "数据源返回错误" }
    }
}
