// SportsTests.swift — 赛事实况的离线单测
//
// 覆盖：
//  - TheSportsDBParser：eventsday 真实形状 JSON fixture（字符串比分 / null 比分 / 无队名跳过）
//  - parseTimestamp 两条路径（strTimestamp UTC ISO → dateEvent+strTime 兜底 → 缺省 00:00:00）
//  - matchState 状态映射（pre / post / live / 未知状态按比分保守推断）
//  - abbreviation(for:) 缩写规则（前 3 字母大写、数字过滤、空名回退原名）
//  - SportsMatch.chipText 三种形态
//  - ESPNParser：scoreboard 真实形状 fixture（state in/post/pre、缩写原生提供、ISO date 无秒）
//  - SportsScoreboard.chipMatch 优先级与 panelMatches 排序截断
//  - SportsLiveService 状态机（loaded / ESPN 回落 / noMatches / unavailable），fetcher 全注入
//  - followedTeams 关注球队持久化（注入 UserDefaults suite）
//
// 零外部依赖、零网络：所有请求经注入的 stub fetcher。

import XCTest
@testable import NotchIsle

final class SportsTests: XCTestCase {

    // MARK: - 公共工具

    /// 固定"今日"：本地时区 2026-11-23 中午（避开 DST 边界）
    private let fixedNow: Date = Calendar.current.date(from:
        DateComponents(year: 2026, month: 11, day: 23, hour: 12))!

    /// 记录 fetcher 被调用过的 URL（线程安全）
    private final class CallRecorder: @unchecked Sendable {
        private let lock = NSLock()
        private var urls: [URL] = []
        func record(_ url: URL) {
            lock.lock(); urls.append(url); lock.unlock()
        }
        func all() -> [URL] {
            lock.lock(); defer { lock.unlock() }
            return urls
        }
    }

    /// 手工构造一场比赛
    private func match(id: String = "e1", home: String = "MUN家", away: String = "CHE客",
                       homeAbbr: String = "MUN", awayAbbr: String = "CHE",
                       state: MatchState = .pre,
                       homeScore: Int? = nil, awayScore: Int? = nil,
                       detail: String = "", start: Date? = nil,
                       league: String = "英超") -> SportsMatch {
        SportsMatch(id: id, league: league, home: home, away: away,
                    homeAbbr: homeAbbr, awayAbbr: awayAbbr,
                    homeScore: homeScore, awayScore: awayScore,
                    state: state, statusDetail: detail, startTime: start)
    }

    // MARK: - TheSportsDB 解析

    /// eventsday.php 真实形状：完场（字符串比分）+ 未开赛（null 比分）+ 数字比分（容错）+ 无队名跳过
    func testTheSportsDBParsesEventsdayFixture() {
        let json = """
        {
          "events": [
            {"idEvent": "2051234", "strLeague": "English Premier League",
             "strHomeTeam": "Brentford", "strAwayTeam": "Everton",
             "intHomeScore": "4", "intAwayScore": "0",
             "strStatus": "FT", "dateEvent": "2026-11-23", "strTime": "15:00:00",
             "strTimestamp": "2026-11-23T15:00:00"},
            {"idEvent": "2051235", "strLeague": "English Premier League",
             "strHomeTeam": "Manchester United", "strAwayTeam": "Chelsea",
             "intHomeScore": null, "intAwayScore": null,
             "strStatus": "Not Started", "strTimestamp": "2026-11-23T20:00:00"},
            {"idEvent": "2051236", "strLeague": "English Premier League",
             "strHomeTeam": "Manchester United", "strAwayTeam": "Chelsea",
             "intHomeScore": 2, "intAwayScore": 1, "strStatus": "2H"},
            {"idEvent": "2051237", "strHomeTeam": null, "strAwayTeam": null,
             "intHomeScore": null, "strStatus": "NS"}
          ]
        }
        """
        let matches = TheSportsDBParser.parse(Data(json.utf8), now: fixedNow)
        XCTAssertEqual(matches.count, 3, "缺队名的事件必须跳过")

        let finished = matches[0]
        XCTAssertEqual(finished.id, "2051234")
        XCTAssertEqual(finished.league, "English Premier League")
        XCTAssertEqual(finished.home, "Brentford")
        XCTAssertEqual(finished.away, "Everton")
        XCTAssertEqual(finished.homeScore, 4)
        XCTAssertEqual(finished.awayScore, 0)
        XCTAssertEqual(finished.state, .post, "FT → 已结束")
        XCTAssertEqual(finished.statusDetail, "FT")
        XCTAssertEqual(finished.homeAbbr, "BRE")

        let upcoming = matches[1]
        XCTAssertEqual(upcoming.state, .pre, "Not Started → 未开赛")
        XCTAssertNil(upcoming.homeScore)
        XCTAssertEqual(upcoming.homeAbbr, "MAN")
        XCTAssertEqual(upcoming.awayAbbr, "CHE")

        let numeric = matches[2]
        XCTAssertEqual(numeric.homeScore, 2, "数字比分（NSNumber）也要解析")
        XCTAssertEqual(numeric.awayScore, 1)
        XCTAssertEqual(numeric.state, .live, "2H → 进行中")
    }

    /// events 为 null / 缺失 / 非 JSON → 空数组（不算错误）
    func testTheSportsDBEmptyEventsYieldEmptyArray() {
        XCTAssertEqual(TheSportsDBParser.parse(Data(#"{"events": null}"#.utf8)), [])
        XCTAssertEqual(TheSportsDBParser.parse(Data(#"{}"#.utf8)), [])
        XCTAssertEqual(TheSportsDBParser.parse(Data("not json".utf8)), [])
    }

    // MARK: - 状态映射

    /// pre：空串 / ns / Not Started（大小写不敏感）
    func testMatchStatePre() {
        let now = fixedNow
        XCTAssertEqual(TheSportsDBParser.matchState(fromStatus: "", homeScore: nil, awayScore: nil, now: now, event: [:]), .pre)
        XCTAssertEqual(TheSportsDBParser.matchState(fromStatus: "ns", homeScore: nil, awayScore: nil, now: now, event: [:]), .pre)
        XCTAssertEqual(TheSportsDBParser.matchState(fromStatus: "Not Started", homeScore: nil, awayScore: nil, now: now, event: [:]), .pre)
    }

    /// post：FT / Match Finished / AET / PEN / After ET / After Pens
    func testMatchStatePost() {
        let now = fixedNow
        for status in ["FT", "Match Finished", "AET", "PEN", "After ET", "After Pens"] {
            XCTAssertEqual(TheSportsDBParser.matchState(fromStatus: status, homeScore: 1, awayScore: 0, now: now, event: [:]),
                           .post, "\(status) → 已结束")
        }
    }

    /// live：1H / 2H / HT / 分钟撇号 / live
    func testMatchStateLive() {
        let now = fixedNow
        for status in ["1H", "2H", "HT", "45'", "live"] {
            XCTAssertEqual(TheSportsDBParser.matchState(fromStatus: status, homeScore: nil, awayScore: nil, now: now, event: [:]),
                           .live, "\(status) → 进行中")
        }
    }

    /// 未知状态：双比分 → 保守 post；无比分 → pre
    func testMatchStateUnknownFallback() {
        let now = fixedNow
        XCTAssertEqual(TheSportsDBParser.matchState(fromStatus: "weird", homeScore: 2, awayScore: 1, now: now, event: [:]), .post)
        XCTAssertEqual(TheSportsDBParser.matchState(fromStatus: "weird", homeScore: 2, awayScore: nil, now: now, event: [:]), .pre)
        XCTAssertEqual(TheSportsDBParser.matchState(fromStatus: "weird", homeScore: nil, awayScore: nil, now: now, event: [:]), .pre)
    }

    // MARK: - 时间戳解析

    /// 主路径：strTimestamp（UTC ISO，无 Z 后缀）→ 2026-11-23T20:00:00Z = 1763928000
    func testParseTimestampPrefersStrTimestamp() {
        let date = TheSportsDBParser.parseTimestamp(["strTimestamp": "2026-11-23T20:00:00"])
        XCTAssertEqual(date?.timeIntervalSince1970, 1_795_464_000)
    }

    /// 兜底路径：dateEvent + strTime（UTC，"yyyy-MM-dd HH:mm:ss"）
    func testParseTimestampFallsBackToEventDatePlusTime() {
        let date = TheSportsDBParser.parseTimestamp(["dateEvent": "2026-11-23", "strTime": "20:45:00"])
        XCTAssertEqual(date?.timeIntervalSince1970, 1_795_466_700)
    }

    /// strTime 缺省 → 当日 00:00:00
    func testParseTimestampDefaultsMidnightWithoutStrTime() {
        let date = TheSportsDBParser.parseTimestamp(["dateEvent": "2026-11-23"])
        XCTAssertEqual(date?.timeIntervalSince1970, 1_795_392_000, "2026-11-23T00:00:00Z")
    }

    /// 两个时间字段全缺 → nil
    func testParseTimestampAbsentFieldsYieldNil() {
        XCTAssertNil(TheSportsDBParser.parseTimestamp([:]))
        XCTAssertNil(TheSportsDBParser.parseTimestamp(["strTimestamp": "garbage"]))
    }

    // MARK: - 缩写与 chip 文本

    func testAbbreviationRules() {
        XCTAssertEqual(TheSportsDBParser.abbreviation(for: "Manchester United"), "MAN", "前 3 字母大写")
        XCTAssertEqual(TheSportsDBParser.abbreviation(for: "Real Madrid"), "REA")
        XCTAssertEqual(TheSportsDBParser.abbreviation(for: "bayern"), "BAY", "小写也大写化")
        XCTAssertEqual(TheSportsDBParser.abbreviation(for: "FC2 Bayern"), "FCB", "数字过滤")
        XCTAssertEqual(TheSportsDBParser.abbreviation(for: "OK"), "OK", "不足 3 字母取全部")
        XCTAssertEqual(TheSportsDBParser.abbreviation(for: ""), "", "空名回退原名")
    }

    /// 未开赛 "MUN–CHE 20:00"；完场 "BRE 4-0 EVE"；缺比分补 "-"
    func testChipTextFormats() {
        let pre = match(state: .pre, detail: "20:00")
        XCTAssertEqual(pre.chipText, "MUN–CHE 20:00")
        XCTAssertEqual(match(state: .pre).chipText, "MUN–CHE", "detail 为空时不带尾巴")

        let post = match(state: .post, homeScore: 4, awayScore: 0)
        XCTAssertEqual(post.chipText, "MUN 4-0 CHE", "完场按 abbr 比分显示")
        let live = match(homeAbbr: "LIV", awayAbbr: "EVE", state: .live)
        XCTAssertEqual(live.chipText, "LIV–EVE", "无比分时退化为缩写对")
    }

    /// 关注球队：大小写不敏感包含匹配
    func testInvolvesAnyOfTeams() {
        let m = match(home: "Manchester United", away: "Chelsea")
        XCTAssertTrue(m.involves(anyOf: ["chelsea"]))
        XCTAssertTrue(m.involves(anyOf: ["Arsenal", "manchester"]))
        XCTAssertFalse(m.involves(anyOf: ["Liverpool"]))
        XCTAssertTrue(m.involves(anyOf: []), "空列表视为不设限")
    }

    // MARK: - ESPN 解析

    /// scoreboard 真实形状：live（state=in，45'）+ post（FT）+ pre（date 无秒 ISO8601）
    func testESPNParserParsesScoreboardFixture() {
        let json = """
        {
          "events": [
            {"id": "401587234", "name": "Brentford vs Everton",
             "date": "2026-11-23T15:00Z",
             "competitions": [{"competitors": [
                 {"homeAway": "home", "score": "2",
                  "team": {"displayName": "Brentford", "abbreviation": "BRE"}},
                 {"homeAway": "away", "score": 1,
                  "team": {"displayName": "Everton", "abbreviation": "EVE"}}
             ]}],
             "status": {"type": {"state": "in", "detail": "45'", "shortDetail": "HT"}}},
            {"id": "401587235", "name": "Arsenal vs Liverpool",
             "date": "2026-11-23T12:30Z",
             "competitions": [{"competitors": [
                 {"homeAway": "home", "score": "3",
                  "team": {"displayName": "Arsenal", "abbreviation": "ARS"}},
                 {"homeAway": "away", "score": "3",
                  "team": {"displayName": "Liverpool", "abbreviation": "LIV"}}
             ]}],
             "status": {"type": {"state": "post", "detail": "FT", "shortDetail": "FT"}}},
            {"id": "401587236", "name": "Chelsea vs Manchester United",
             "date": "2026-11-23T20:00Z",
             "competitions": [{"competitors": [
                 {"homeAway": "home",
                  "team": {"displayName": "Chelsea", "abbreviation": "CHE"}},
                 {"homeAway": "away",
                  "team": {"displayName": "Manchester United", "abbreviation": "MUN"}}
             ]}],
             "status": {"type": {"state": "pre", "detail": "", "shortDetail": ""}}}
          ]
        }
        """
        let matches = ESPNParser.parse(Data(json.utf8))
        XCTAssertEqual(matches.count, 3)

        let live = matches[0]
        XCTAssertEqual(live.id, "401587234")
        XCTAssertEqual(live.state, .live, "state=in → 进行中")
        XCTAssertEqual(live.statusDetail, "45'", "优先 detail")
        XCTAssertEqual(live.homeAbbr, "BRE")
        XCTAssertEqual(live.homeScore, 2, "字符串比分")
        XCTAssertEqual(live.awayScore, 1, "数字比分")
        XCTAssertEqual(live.startTime?.timeIntervalSince1970, 1_795_446_000, "2026-11-23T15:00Z")
        XCTAssertEqual(live.league, "Brentford vs Everton", "解析器取事件 name 作标签")

        let post = matches[1]
        XCTAssertEqual(post.state, .post, "state=post → 已结束")
        XCTAssertEqual(post.statusDetail, "FT")

        let pre = matches[2]
        XCTAssertEqual(pre.state, .pre, "state=pre → 未开赛")
        XCTAssertEqual(pre.startTime?.timeIntervalSince1970, 1_795_464_000, "无秒 ISO date 也能解析")
        XCTAssertNil(pre.homeScore, "未开赛无比分字段")
    }

    /// 非 JSON / 缺 competitors → 空数组
    func testESPNParserRejectsMalformedData() {
        XCTAssertEqual(ESPNParser.parse(Data("garbage".utf8)), [])
        XCTAssertEqual(ESPNParser.parse(Data(#"{"events": [{"id": "x"}]}"#.utf8)), [])
    }

    // MARK: - chip 选择与面板排序

    /// chip 优先级：live 首场 > pre 最近开球 > post 首场
    func testChipMatchPriority() {
        let post = match(id: "p", state: .post, start: fixedNow)
        let preEarly = match(id: "pe", state: .pre, start: fixedNow.addingTimeInterval(3600))
        let preLate = match(id: "pl", state: .pre, start: fixedNow.addingTimeInterval(7200))
        let live = match(id: "l", state: .live, start: fixedNow)

        XCTAssertEqual(SportsScoreboard.chipMatch(for: [post, preEarly, preLate, live])?.id, "l",
                       "live 优先")
        XCTAssertEqual(SportsScoreboard.chipMatch(for: [post, preLate, preEarly])?.id, "pe",
                       "无 live → 最近的 pre")
        XCTAssertEqual(SportsScoreboard.chipMatch(for: [post, preLate, preEarly])?.id, "pe")
        XCTAssertEqual(SportsScoreboard.chipMatch(for: [post])?.id, "p", "只剩完场 → 完场")
        XCTAssertNil(SportsScoreboard.chipMatch(for: []), "空列表隐藏 chip")
    }

    /// 面板：live 前置，其余按开球时间升序，截断 limit
    func testPanelMatchesOrdersAndLimits() {
        let late = match(id: "late", state: .pre, start: fixedNow.addingTimeInterval(7200))
        let early = match(id: "early", state: .pre, start: fixedNow.addingTimeInterval(3600))
        let live = match(id: "live", state: .live)
        let post = match(id: "post", state: .post, start: fixedNow)

        let ordered = SportsScoreboard.panelMatches(for: [late, post, live, early])
        XCTAssertEqual(ordered.map(\.id), ["live", "post", "early", "late"],
                       "live 在前，其余按时间升序")

        XCTAssertEqual(SportsScoreboard.panelMatches(for: ordered, limit: 2).map(\.id),
                       ["live", "post"], "按 limit 截断")
    }

    // MARK: - 服务状态机（fetcher 注入）

    /// 构造被测服务：主源/回落按 URL 域名分流，可分别给出数据或抛错
    private func makeService(primary: Result<Data, Error>?, fallback: Result<Data, Error>?,
                             calls: CallRecorder, defaults: UserDefaults) -> SportsLiveService {
        let primaryData = primary
        let fallbackData = fallback
        let recorder = calls
        let fetcher: SportsLiveService.Fetcher = { url in
            recorder.record(url)
            let isPrimary = url.absoluteString.contains("thesportsdb")
            let outcome = isPrimary ? primaryData : fallbackData
            switch outcome {
            case .success(let data): return data
            case .failure(let error): throw error
            case nil: throw URLError(.badURL) // 未配置 = 直接失败
            }
        }
        return SportsLiveService(fetcher: fetcher, nowProvider: { self.fixedNow }, defaults: defaults)
    }

    private var suiteName: String { "SportsTests-\(UUID().uuidString)" }

    /// 轮询等待 refresh 异步完成（stub fetcher 无延迟，2s 足够）
    private func waitFinalState(_ service: SportsLiveService) async -> SportsLiveService.LoadState {
        let deadline = Date().addingTimeInterval(2)
        while Date() < deadline {
            if service.loadState != .loading { return service.loadState }
            try? await Task.sleep(nanoseconds: 20_000_000)
        }
        return service.loadState
    }

    @MainActor
    func testServiceRefreshLoadsPrimarySource() async {
        let calls = CallRecorder()
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let service = makeService(primary: .success(Data(Self.eventsdayFixture.utf8)),
                                  fallback: nil, calls: calls, defaults: defaults)

        XCTAssertEqual(service.loadState, .idle)
        service.refresh()
        XCTAssertEqual(service.loadState, .loading, "refresh 同步先置 loading")
        let state = await waitFinalState(service)
        XCTAssertEqual(state, .loaded)
        XCTAssertEqual(service.matches.count, 3)
        XCTAssertEqual(service.lastUpdated, fixedNow)
        XCTAssertTrue(calls.all().allSatisfy { $0.absoluteString.contains("thesportsdb") },
                      "主源成功时不触回落")
    }

    @MainActor
    func testServiceRefreshFallsBackToESPNWhenPrimaryFails() async {
        let calls = CallRecorder()
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let service = makeService(primary: .failure(URLError(.timedOut)),
                                  fallback: .success(Data(Self.espnFixture.utf8)),
                                  calls: calls, defaults: defaults)

        service.refresh()
        let state = await waitFinalState(service)
        XCTAssertEqual(state, .loaded)
        XCTAssertEqual(service.matches.count, 3, "回落 ESPN 数据")
        XCTAssertTrue(calls.all().contains { $0.absoluteString.contains("espn") },
                      "主源失败必须触达回落源")
    }

    @MainActor
    func testServiceRefreshNoMatchesWhenSourcesSucceedEmpty() async {
        let calls = CallRecorder()
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }
        // 主源成功但无赛事，回落也成功但无赛事 → noMatches（而非 unavailable）
        let service = makeService(primary: .success(Data(#"{"events": []}"#.utf8)),
                                  fallback: .success(Data(#"{"events": []}"#.utf8)),
                                  calls: calls, defaults: defaults)

        service.refresh()
        let state = await waitFinalState(service)
        XCTAssertEqual(state, .noMatches)
        XCTAssertTrue(service.matches.isEmpty)
    }

    @MainActor
    func testServiceRefreshUnavailableWhenBothSourcesFail() async {
        let calls = CallRecorder()
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let service = makeService(primary: .failure(URLError(.timedOut)),
                                  fallback: .failure(URLError(.timedOut)),
                                  calls: calls, defaults: defaults)

        service.refresh()
        let state = await waitFinalState(service)
        XCTAssertEqual(state, .unavailable, "两源全败 → 不可用")
        XCTAssertTrue(service.matches.isEmpty)
    }

    @MainActor
    func testServiceStopResetsToIdle() {
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let service = makeService(primary: nil, fallback: nil,
                                  calls: CallRecorder(), defaults: defaults)
        service.setRunning(false) // 从未启动 → 幂等复位
        XCTAssertEqual(service.loadState, .idle)
        XCTAssertTrue(service.matches.isEmpty)
        XCTAssertFalse(service.isEnabled)
    }

    /// 主源 URL 按 nowProvider 的"今日"拼装；免费 key 契约
    func testTodayStringAndContractConstants() {
        XCTAssertEqual(SportsLiveService.todayString(from: fixedNow), "2026-11-23")
        XCTAssertEqual(SportsLiveService.sportsDBKey, "123", "免费 test key 契约")
    }

    // MARK: - 关注球队持久化

    @MainActor
    func testFollowedTeamsFollowUnfollowAndPersist() {
        let suite = suiteName
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }

        let service = SportsLiveService(fetcher: { _ in Data() },
                                        nowProvider: { self.fixedNow },
                                        defaults: defaults)
        XCTAssertTrue(service.followedTeams.isEmpty)
        service.follow("Liverpool")
        service.follow("Liverpool") // 重复 follow 去重
        service.follow("Arsenal")
        XCTAssertEqual(service.followedTeams, ["Liverpool", "Arsenal"])
        service.unfollow("Liverpool")
        XCTAssertEqual(service.followedTeams, ["Arsenal"])

        // 新实例读回同一 suite → 持久化生效
        let reloaded = SportsLiveService(fetcher: { _ in Data() },
                                         nowProvider: { self.fixedNow },
                                         defaults: defaults)
        XCTAssertEqual(reloaded.followedTeams, ["Arsenal"])
    }

    // MARK: - fixtures（与上面断言共用）

    private static let eventsdayFixture = """
    {
      "events": [
        {"idEvent": "2051234", "strLeague": "English Premier League",
         "strHomeTeam": "Brentford", "strAwayTeam": "Everton",
         "intHomeScore": "4", "intAwayScore": "0", "strStatus": "FT"},
        {"idEvent": "2051235", "strLeague": "English Premier League",
         "strHomeTeam": "Manchester United", "strAwayTeam": "Chelsea",
         "intHomeScore": null, "intAwayScore": null,
         "strStatus": "Not Started", "strTimestamp": "2026-11-23T20:00:00"},
        {"idEvent": "2051236", "strHomeTeam": "Manchester United", "strAwayTeam": "Chelsea",
         "intHomeScore": 2, "intAwayScore": 1, "strStatus": "2H"}
      ]
    }
    """

    private static let espnFixture = """
    {
      "events": [
        {"id": "401587234", "name": "Brentford vs Everton", "date": "2026-11-23T15:00Z",
         "competitions": [{"competitors": [
             {"homeAway": "home", "score": "2",
              "team": {"displayName": "Brentford", "abbreviation": "BRE"}},
             {"homeAway": "away", "score": 1,
              "team": {"displayName": "Everton", "abbreviation": "EVE"}}]}],
         "status": {"type": {"state": "in", "detail": "45'", "shortDetail": "HT"}}},
        {"id": "401587235", "name": "Arsenal vs Liverpool", "date": "2026-11-23T12:30Z",
         "competitions": [{"competitors": [
             {"homeAway": "home", "score": "3",
              "team": {"displayName": "Arsenal", "abbreviation": "ARS"}},
             {"homeAway": "away", "score": "3",
              "team": {"displayName": "Liverpool", "abbreviation": "LIV"}}]}],
         "status": {"type": {"state": "post", "detail": "FT", "shortDetail": "FT"}}},
        {"id": "401587236", "name": "Chelsea vs Manchester United", "date": "2026-11-23T20:00Z",
         "competitions": [{"competitors": [
             {"homeAway": "home", "team": {"displayName": "Chelsea", "abbreviation": "CHE"}},
             {"homeAway": "away", "team": {"displayName": "Manchester United", "abbreviation": "MUN"}}]}],
         "status": {"type": {"state": "pre", "detail": "", "shortDetail": ""}}}
      ]
    }
    """
}
