// SportsLiveService.swift — 灵动岛赛事实况
//
// 数据源（双源降级）：
//   主源 TheSportsDB（免费 test key "123"；key "3" 已被官方永久禁用）
//     https://www.thesportsdb.com/api/v1/json/123/eventsday.php?d=YYYY-MM-DD&s=Soccer
//   回落 ESPN 公开端点
//     https://site.api.espn.com/apis/site/v2/sports/soccer/eng.1/scoreboard
//
// 语义：
//   * 主源请求失败或返回空列表 → 尝试 ESPN；两源皆失败 → unavailable（UI 显示
//     「暂无比赛」并保持不崩溃）；有响应但确无赛事 → noMatches。
//   * 30s 轮询；island chip 显示进行中比分（live 优先，其次未开赛，最后完场）。
//   * 关注球队持久化于 UserDefaults（key notchisle.sports.followedTeams）。
//   * 解析器与状态机均为纯函数/可注入 fetcher，单测全离线。

import Foundation
import Combine

// MARK: - 数据模型

/// 比赛阶段：未开始 / 进行中 / 已结束
public enum MatchState: String, Codable, Equatable, Sendable, CaseIterable {
    case pre
    case live
    case post
}

/// 单场比赛（两源解析后归一到同一模型）
public struct SportsMatch: Equatable, Identifiable, Codable, Sendable {
    public var id: String
    public var league: String
    public var home: String
    public var away: String
    /// 队名缩写（ESPN 原生提供；TheSportsDB 缺省时取队名前 3 字母大写）
    public var homeAbbr: String
    public var awayAbbr: String
    public var homeScore: Int?
    public var awayScore: Int?
    public var state: MatchState
    /// 状态文本（"FT" / "45'" / "20:00" 等原始描述）
    public var statusDetail: String
    /// 开球时间（本地时区解析，可能为 nil）
    public var startTime: Date?

    public init(id: String, league: String, home: String, away: String,
                homeAbbr: String, awayAbbr: String,
                homeScore: Int?, awayScore: Int?,
                state: MatchState, statusDetail: String, startTime: Date?) {
        self.id = id
        self.league = league
        self.home = home
        self.away = away
        self.homeAbbr = homeAbbr
        self.awayAbbr = awayAbbr
        self.homeScore = homeScore
        self.awayScore = awayScore
        self.state = state
        self.statusDetail = statusDetail
        self.startTime = startTime
    }

    /// 灵动岛 chip 文本：进行中/完场 "BRE 4-0 EVE"；未开赛 "MUN–CHE 20:00"；
    /// live/post 无比分时退化为 "LIV–EVE"（不显示占位横杠）。
    public var chipText: String {
        switch state {
        case .pre:
            let time = statusDetail.isEmpty ? "" : " \(statusDetail)"
            return "\(homeAbbr)–\(awayAbbr)\(time)"
        case .live, .post:
            if homeScore == nil && awayScore == nil {
                return "\(homeAbbr)–\(awayAbbr)"
            }
            let hs = homeScore.map(String.init) ?? "-"
            let as_ = awayScore.map(String.init) ?? "-"
            return "\(homeAbbr) \(hs)-\(as_) \(awayAbbr)"
        }
    }

    /// 该场是否涉及关注球队（大小写不敏感包含匹配；空列表视为不设限）
    public func involves(anyOf teams: [String]) -> Bool {
        guard !teams.isEmpty else { return true }
        let lower = teams.map { $0.lowercased() }
        return lower.contains { home.lowercased().contains($0) || away.lowercased().contains($0) }
    }
}

// MARK: - TheSportsDB 解析器（纯函数）

public enum TheSportsDBParser {

    /// 解析 eventsday.php 响应。events 为 null 或缺失 → 空数组（不算错误）。
    public static func parse(_ data: Data, now: Date = Date()) -> [SportsMatch] {
        guard let root = try? JSONSerialization.jsonObject(with: data),
              let dict = root as? [String: Any],
              let events = dict["events"] as? [[String: Any]]
        else { return [] }
        return events.compactMap { parseEvent($0, now: now) }
    }

    static func parseEvent(_ e: [String: Any], now: Date) -> SportsMatch? {
        guard let home = e["strHomeTeam"] as? String, !home.isEmpty,
              let away = e["strAwayTeam"] as? String, !away.isEmpty
        else { return nil }

        let id = (e["idEvent"] as? String) ?? "\(home)-\(away)"
        let league = (e["strLeague"] as? String) ?? ""

        // 比分：TheSportsDB 用字符串数字（"4"），未开赛为 null
        let hs = (e["intHomeScore"] as? String).flatMap(Int.init)
            ?? (e["intHomeScore"] as? NSNumber).map { $0.intValue }
        let as_ = (e["intAwayScore"] as? String).flatMap(Int.init)
            ?? (e["intAwayScore"] as? NSNumber).map { $0.intValue }

        let rawStatus = ((e["strStatus"] as? String) ?? "").trimmingCharacters(in: .whitespaces)
        let state = matchState(fromStatus: rawStatus, homeScore: hs, awayScore: as_, now: now, event: e)

        // 开球时间：优先 strTimestamp（ISO8601），退化 dateEvent + strTime
        let start = parseTimestamp(e)

        return SportsMatch(
            id: id,
            league: league,
            home: home,
            away: away,
            homeAbbr: abbreviation(for: home),
            awayAbbr: abbreviation(for: away),
            homeScore: hs,
            awayScore: as_,
            state: state,
            statusDetail: rawStatus.isEmpty ? displayTime(start) : rawStatus,
            startTime: start
        )
    }

    /// 状态推断：免费 key 无实时 live 字段，用 strStatus 语义近似——
    /// NS/空 → pre；FT/AET/PEN/Match Finished → post；其余（1H/2H/HT/45'）→ live。
    static func matchState(fromStatus status: String,
                           homeScore: Int?, awayScore: Int?,
                           now: Date, event: [String: Any]) -> MatchState {
        let s = status.lowercased()
        if s.isEmpty || s == "ns" || s == "not started" {
            return .pre
        }
        if s == "ft" || s == "match finished" || s == "aet" || s == "pen" || s == "after et" || s == "after pens" {
            return .post
        }
        // 半场/进行中标记
        if s.hasPrefix("1h") || s.hasPrefix("2h") || s == "ht" || s.contains("'") || s == "live" {
            return .live
        }
        // 有比分且状态未知：保守视为 post（比分已定格）
        if homeScore != nil && awayScore != nil { return .post }
        return .pre
    }

    /// strTimestamp（如 "2026-11-23T20:00:00"，UTC）→ Date；失败再试 dateEvent+strTime
    static func parseTimestamp(_ e: [String: Any]) -> Date? {
        if let ts = e["strTimestamp"] as? String, !ts.isEmpty {
            let formatter = DateFormatter()
            formatter.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"
            formatter.timeZone = TimeZone(identifier: "UTC")
            formatter.locale = Locale(identifier: "en_US_POSIX")
            if let d = formatter.date(from: ts) { return d }
        }
        if let dateStr = e["dateEvent"] as? String {
            let timeStr = (e["strTime"] as? String) ?? "00:00:00"
            let formatter = DateFormatter()
            formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
            formatter.timeZone = TimeZone(identifier: "UTC")
            formatter.locale = Locale(identifier: "en_US_POSIX")
            if let d = formatter.date(from: "\(dateStr) \(timeStr)") { return d }
        }
        return nil
    }

    /// 队名缩写：TheSportsDB 无原生缩写 → 取前 3 个字母大写
    static func abbreviation(for team: String) -> String {
        let letters = team.filter { $0.isLetter }
        let prefix = String(letters.prefix(3))
        return prefix.isEmpty ? team : prefix.uppercased()
    }

    /// 未开赛时 chip 上的本地时间（HH:mm）
    static func displayTime(_ date: Date?) -> String {
        guard let date else { return "" }
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        return formatter.string(from: date)
    }
}

// MARK: - ESPN 解析器（纯函数）

public enum ESPNParser {

    /// ESPN 的 date 可能是 "2026-11-23T20:00Z"（无秒）或带秒/带毫秒的 ISO8601。
    /// ISO8601DateFormatter 默认要求秒，这里按宽松顺序逐级回退。
    static func parseISODate(_ raw: String) -> Date? {
        let s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty else { return nil }
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime]
        if let d = iso.date(from: s) { return d }
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = iso.date(from: s) { return d }
        for format in ["yyyy-MM-dd'T'HH:mm:ssZZZZZ",
                       "yyyy-MM-dd'T'HH:mmZZZZZ",
                       "yyyy-MM-dd'T'HH:mm:ss",
                       "yyyy-MM-dd'T'HH:mm"] {
            let f = DateFormatter()
            f.dateFormat = format
            f.timeZone = TimeZone(identifier: "UTC")
            f.locale = Locale(identifier: "en_US_POSIX")
            if let d = f.date(from: s) { return d }
        }
        return nil
    }

    /// 解析 site.api.espn.com scoreboard 响应。
    public static func parse(_ data: Data) -> [SportsMatch] {
        guard let root = try? JSONSerialization.jsonObject(with: data),
              let dict = root as? [String: Any],
              let events = dict["events"] as? [[String: Any]]
        else { return [] }
        return events.compactMap(parseEvent)
    }

    static func parseEvent(_ e: [String: Any]) -> SportsMatch? {
        guard let id = e["id"] as? String else { return nil }
        guard let competitions = e["competitions"] as? [[String: Any]],
              let comp = competitions.first else { return nil }

        guard let competitors = comp["competitors"] as? [[String: Any]] else { return nil }
        var home: (name: String, abbr: String, score: Int?)?
        var away: (name: String, abbr: String, score: Int?)?
        for c in competitors {
            guard let team = c["team"] as? [String: Any] else { continue }
            let name = (team["displayName"] as? String) ?? (team["name"] as? String) ?? ""
            let abbr = (team["abbreviation"] as? String) ?? TheSportsDBParser.abbreviation(for: name)
            // score 可能是字符串数字
            let score = (c["score"] as? String).flatMap(Int.init)
                ?? (c["score"] as? NSNumber).map { $0.intValue }
            let side = (name: name, abbr: abbr, score: score)
            if (c["homeAway"] as? String) == "home" { home = side } else { away = side }
        }
        guard let home, let away, !home.name.isEmpty, !away.name.isEmpty else { return nil }

        // 状态：status.type.state ∈ pre/in/post；detail 为人类可读文本
        var state = MatchState.pre
        var detail = ""
        if let status = e["status"] as? [String: Any],
           let type = status["type"] as? [String: Any] {
            detail = (type["detail"] as? String) ?? (type["shortDetail"] as? String) ?? ""
            switch (type["state"] as? String) ?? "" {
            case "in": state = .live
            case "post": state = .post
            default: state = .pre
            }
        }

        // date：ISO8601（如 "2026-11-23T20:00Z"，可能无秒）
        let start: Date? = (e["date"] as? String).flatMap { parseISODate($0) }

        return SportsMatch(
            id: id,
            league: (e["name"] as? String) ?? "",
            home: home.name,
            away: away.name,
            homeAbbr: home.abbr,
            awayAbbr: away.abbr,
            homeScore: home.score,
            awayScore: away.score,
            state: state,
            statusDetail: detail,
            startTime: start
        )
    }
}

// MARK: - chip 选择（纯函数）

public enum SportsScoreboard {

    /// 灵动岛 chip：live 首场 > pre 最近开球 > post 首场；空列表返回 nil（隐藏 chip）。
    public static func chipMatch(for matches: [SportsMatch]) -> SportsMatch? {
        if let live = matches.first(where: { $0.state == .live }) { return live }
        let upcoming = matches
            .filter { $0.state == .pre }
            .sorted { ($0.startTime ?? .distantFuture) < ($1.startTime ?? .distantFuture) }
        if let first = upcoming.first { return first }
        return matches.first(where: { $0.state == .post })
    }

    /// 展开面板的赛程列表：进行中在前，其余按开球时间排序，截取前 limit 场。
    public static func panelMatches(for matches: [SportsMatch], limit: Int = 6) -> [SportsMatch] {
        let live = matches.filter { $0.state == .live }
        let others = matches
            .filter { $0.state != .live }
            .sorted { ($0.startTime ?? .distantFuture) < ($1.startTime ?? .distantFuture) }
        return Array((live + others).prefix(limit))
    }
}

// MARK: - 服务

/// 赛事实况服务：BaseFeatureService 模式（toggle → start/stop），30s 轮询。
/// fetcher 可注入，测试离线驱动状态机。
public final class SportsLiveService: ObservableObject, FeatureService {

    public static var shared = SportsLiveService()

    // FeatureService conformance（toggle 生命周期 → setRunning）
    public var isEnabled: Bool { timer != nil }
    public func start() throws { setRunning(true) }
    public func stop() throws { setRunning(false) }

    /// 加载状态机
    public enum LoadState: Equatable, Sendable {
        case idle        // 从未加载
        case loading     // 请求中
        case loaded      // 有赛事
        case noMatches   // 两源都成功但确实无赛事
        case unavailable // 两源都失败（网络/解析）
    }

    /// 网络抓取闭包（默认 URLSession；测试注入 stub）
    public typealias Fetcher = @Sendable (URL) async throws -> Data

    public let feature = AppFeature.sportsLive

    @Published public private(set) var matches: [SportsMatch] = []
    @Published public private(set) var loadState: LoadState = .idle
    @Published public private(set) var lastUpdated: Date?
    /// 关注球队（持久化；UI 星标与置顶用）
    @Published public var followedTeams: [String] {
        didSet { saveFollowedTeams() }
    }

    private var timer: Timer?
    private let fetcher: Fetcher
    private let primaryURL: URL
    private let fallbackURL: URL
    private let refreshInterval: TimeInterval
    private let nowProvider: @Sendable () -> Date
    private let defaults: UserDefaults

    /// TheSportsDB 免费 test key（"3" 已被官方禁用，"123" 为现行 test key）
    public static let sportsDBKey = "123"

    public init(fetcher: @escaping Fetcher = { url in
        let (data, _) = try await URLSession.shared.data(from: url)
        return data
    },
                primaryURL: URL? = nil,
                fallbackURL: URL? = nil,
                refreshInterval: TimeInterval = 30,
                nowProvider: @escaping @Sendable () -> Date = { Date() },
                defaults: UserDefaults = .standard) {
        self.fetcher = fetcher
        self.refreshInterval = refreshInterval
        self.nowProvider = nowProvider
        self.defaults = defaults

        // 主源：TheSportsDB 今日全部足球赛事（s=Soccer 覆盖面广，免 league id 硬编码）
        let day = Self.todayString(from: nowProvider())
        self.primaryURL = primaryURL ?? URL(string:
            "https://www.thesportsdb.com/api/v1/json/\(Self.sportsDBKey)/eventsday.php?d=\(day)&s=Soccer")!
        // 回落：ESPN 英超 scoreboard
        self.fallbackURL = fallbackURL ?? URL(string:
            "https://site.api.espn.com/apis/site/v2/sports/soccer/eng.1/scoreboard")!

        // 关注球队持久化读取
        if let raw = defaults.string(forKey: DefaultsKey.sportsFollowedTeams.rawValue),
           let decoded = try? JSONDecoder().decode([String].self, from: Data(raw.utf8)) {
            self.followedTeams = decoded
        } else {
            self.followedTeams = []
        }
    }

    // MARK: 生命周期

    /// 幂等启动：注册定时器并立即抓取一次。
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
            matches = []
            loadState = .idle
        }
    }

    // MARK: 抓取与状态机

    /// 单次刷新（主源 → 空或失败回落 ESPN → unavailable）。
    /// 公开供测试直接调用；生产由定时器驱动。
    public func refresh() {
        loadState = .loading
        let now = nowProvider()
        let primary = primaryURL
        let fallback = fallbackURL
        let fetch = fetcher
        Task { [weak self] in
            var result: [SportsMatch] = []
            var primaryOK = false

            // ① 主源 TheSportsDB
            do {
                let data = try await fetch(primary)
                result = TheSportsDBParser.parse(data, now: now)
                primaryOK = true
            } catch {
                // 主源失败 → 落入回落
            }

            // ② 主源失败或空 → ESPN 回落
            if !primaryOK || result.isEmpty {
                do {
                    let data = try await fetch(fallback)
                    let espn = ESPNParser.parse(data)
                    if !espn.isEmpty { result = espn }
                } catch {
                    // 回落也失败
                }
            }

            await MainActor.run { [weak self] in
                guard let self else { return }
                if result.isEmpty {
                    // 两源都试过：网络全败 → unavailable；请求成功但无赛事 → noMatches
                    self.loadState = primaryOK ? .noMatches : .unavailable
                    self.matches = []
                } else {
                    self.matches = result
                    self.loadState = .loaded
                }
                self.lastUpdated = now
            }
        }
    }

    /// 灵动岛 chip 当前比赛
    public var chipMatch: SportsMatch? { SportsScoreboard.chipMatch(for: matches) }
    /// 展开面板赛程
    public var panelMatches: [SportsMatch] { SportsScoreboard.panelMatches(for: matches) }

    // MARK: 关注球队持久化

    public func follow(_ team: String) {
        guard !followedTeams.contains(team) else { return }
        followedTeams.append(team)
    }

    public func unfollow(_ team: String) {
        followedTeams.removeAll { $0 == team }
    }

    private func saveFollowedTeams() {
        guard let data = try? JSONEncoder().encode(followedTeams) else { return }
        defaults.set(String(data: data, encoding: .utf8), forKey: DefaultsKey.sportsFollowedTeams.rawValue)
    }

    // MARK: 日期

    /// 本地时区今日 YYYY-MM-DD
    public static func todayString(from date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: date)
    }
}
