//
//  SearchTests.swift
//  AniTVTests
//
//  Created by Codex on 2026/11/25.
//

import Foundation
import XCTest
@testable import AniTV

final class SearchTests: XCTestCase {

    func testDecodeBangumiSearchSubjectsResponse() throws {
        let json = """
        {
          "data": [
            {
              "id": 400602,
              "type": 2,
              "name": "葬送のフリーレン",
              "name_cn": "葬送的芙莉莲",
              "date": "2023-09-29",
              "platform": "TV",
              "summary": "魔法使芙莉莲的旅途",
              "image": "https://lain.bgm.tv/pic/cover/l/13/c5/400602_ZI8Y9.jpg",
              "images": {
                "small": "https://lain.bgm.tv/r/200/pic/cover/l/13/c5/400602_ZI8Y9.jpg",
                "grid": "https://lain.bgm.tv/r/100/pic/cover/l/13/c5/400602_ZI8Y9.jpg",
                "large": "https://lain.bgm.tv/pic/cover/l/13/c5/400602_ZI8Y9.jpg",
                "medium": "https://lain.bgm.tv/r/800/pic/cover/l/13/c5/400602_ZI8Y9.jpg",
                "common": "https://lain.bgm.tv/r/400/pic/cover/l/13/c5/400602_ZI8Y9.jpg"
              },
              "rating": {
                "rank": 43,
                "total": 36998,
                "count": {"10": 7551},
                "score": 8.5
              },
              "eps": 28,
              "total_episodes": 28,
              "nsfw": false
            },
            {
              "id": 515759,
              "type": 2,
              "name": "葬送のフリーレン 第2期",
              "name_cn": "",
              "image": "https://lain.bgm.tv/pic/cover/l/example.jpg",
              "rating": {
                "rank": 0,
                "total": 0,
                "score": 0
              },
              "nsfw": false
            }
          ],
          "total": 28,
          "limit": 20,
          "offset": 0
        }
        """

        let data = try XCTUnwrap(json.data(using: .utf8))
        let response = try JSONDecoder().decode(BangumiSearchSubjectsResponseDTO.self, from: data)

        XCTAssertEqual(response.total, 28)
        XCTAssertEqual(response.limit, 20)
        XCTAssertEqual(response.offset, 0)
        XCTAssertEqual(response.data.count, 2)

        let first = response.data[0]
        XCTAssertEqual(first.id, 400602)
        XCTAssertEqual(first.displayTitle, "葬送的芙莉莲")
        XCTAssertEqual(first.rating.score, 8.5, accuracy: 0.001)
        XCTAssertEqual(first.rating.rank, 43)
        XCTAssertEqual(first.posterURL?.absoluteString, "https://lain.bgm.tv/pic/cover/l/13/c5/400602_ZI8Y9.jpg")

        let second = response.data[1]
        XCTAssertEqual(second.displayTitle, "葬送のフリーレン 第2期")
        XCTAssertEqual(second.posterURL?.absoluteString, "https://lain.bgm.tv/pic/cover/l/example.jpg")

        let posterItem = SearchService.makePosterItem(from: first)
        XCTAssertEqual(posterItem.id, 400602)
        XCTAssertEqual(posterItem.title, "葬送的芙莉莲")
        XCTAssertEqual(posterItem.subtitle, "评分 8.5")
    }

    func testExtractSuggestionsDeduplicationAndLimit() {
        let subjects = [
            BangumiSearchSubjectDTO(id: 1, name: "Frieren", nameCN: "葬送的芙莉莲"),
            BangumiSearchSubjectDTO(id: 2, name: "Frieren Copy", nameCN: "葬送的芙莉莲"),
            BangumiSearchSubjectDTO(id: 3, name: "   ", nameCN: "  "),
            BangumiSearchSubjectDTO(id: 4, name: "Sousou no Frieren", nameCN: ""),
            BangumiSearchSubjectDTO(id: 5, name: "Item 5", nameCN: "条目5"),
            BangumiSearchSubjectDTO(id: 6, name: "Item 6", nameCN: "条目6"),
            BangumiSearchSubjectDTO(id: 7, name: "Item 7", nameCN: "条目7"),
            BangumiSearchSubjectDTO(id: 8, name: "Item 8", nameCN: "条目8"),
            BangumiSearchSubjectDTO(id: 9, name: "Item 9", nameCN: "条目9"),
            BangumiSearchSubjectDTO(id: 10, name: "Item 10", nameCN: "条目10")
        ]

        let suggestions = SearchService.extractSuggestions(
            from: subjects,
            pinnedTitle: "葬送的芙莉莲",
            limit: 6
        )

        XCTAssertEqual(
            suggestions,
            ["葬送的芙莉莲", "Sousou no Frieren", "条目5", "条目6", "条目7", "条目8"]
        )
    }

    func testExactBgmIDParsing() {
        XCTAssertEqual(SearchService.exactBgmID(from: "400602"), 400602)
        XCTAssertEqual(SearchService.exactBgmID(from: "515759"), 515759)
        XCTAssertNil(SearchService.exactBgmID(from: "0"))
        XCTAssertNil(SearchService.exactBgmID(from: "-12"))
        XCTAssertNil(SearchService.exactBgmID(from: "+12"))
        XCTAssertNil(SearchService.exactBgmID(from: "400602a"))
        XCTAssertNil(SearchService.exactBgmID(from: "芙莉莲"))
        XCTAssertNil(SearchService.exactBgmID(from: ""))
    }

    func testSearchHistoryTableCRUD() async throws {
        let database = try AniTVDatabase.makeInMemoryDatabase()

        try await AniTVDatabase.recordSearchHistory(
            "芙莉莲",
            searchedAt: Date(timeIntervalSince1970: 100),
            maxEntries: 3,
            in: database
        )
        try await AniTVDatabase.recordSearchHistory(
            "孤独摇滚",
            searchedAt: Date(timeIntervalSince1970: 200),
            maxEntries: 3,
            in: database
        )
        try await AniTVDatabase.recordSearchHistory(
            "   ",
            searchedAt: Date(timeIntervalSince1970: 250),
            maxEntries: 3,
            in: database
        )
        try await AniTVDatabase.recordSearchHistory(
            "物语",
            searchedAt: Date(timeIntervalSince1970: 300),
            maxEntries: 3,
            in: database
        )

        var history = try await AniTVDatabase.fetchSearchHistory(in: database)
        XCTAssertEqual(history, ["物语", "孤独摇滚", "芙莉莲"])

        // Re-inserting existing keyword promotes it to the top without duplicating
        try await AniTVDatabase.recordSearchHistory(
            "芙莉莲",
            searchedAt: Date(timeIntervalSince1970: 400),
            maxEntries: 3,
            in: database
        )
        history = try await AniTVDatabase.fetchSearchHistory(in: database)
        XCTAssertEqual(history, ["芙莉莲", "物语", "孤独摇滚"])

        // Inserting a 4th keyword prunes the oldest entry ("孤独摇滚")
        try await AniTVDatabase.recordSearchHistory(
            "命运石之门",
            searchedAt: Date(timeIntervalSince1970: 500),
            maxEntries: 3,
            in: database
        )
        history = try await AniTVDatabase.fetchSearchHistory(in: database)
        XCTAssertEqual(history, ["命运石之门", "芙莉莲", "物语"])

        // Single delete
        try await AniTVDatabase.deleteSearchHistory("芙莉莲", in: database)
        history = try await AniTVDatabase.fetchSearchHistory(in: database)
        XCTAssertEqual(history, ["命运石之门", "物语"])

        // Clear all
        try await AniTVDatabase.clearSearchHistory(in: database)
        history = try await AniTVDatabase.fetchSearchHistory(in: database)
        XCTAssertTrue(history.isEmpty)
    }

    @MainActor
    func testSearchStoreKeepsSuggestionsWhileTypingUntilAutocompleteUpdates() async throws {
        actor SearchCoordinator {
            private var suspendedKeywords: Set<String> = []
            private var startedContinuations: [String: CheckedContinuation<Void, Never>] = [:]
            private var releaseContinuations: [String: CheckedContinuation<SearchSubjectsPage, Never>] = [:]
            private var startedKeywords: Set<String> = []

            func suspend(keyword: String) {
                suspendedKeywords.insert(keyword)
            }

            func waitUntilStarted(keyword: String) async {
                if startedKeywords.contains(keyword) {
                    return
                }
                await withCheckedContinuation { continuation in
                    startedContinuations[keyword] = continuation
                }
            }

            func resume(keyword: String, with page: SearchSubjectsPage) {
                releaseContinuations.removeValue(forKey: keyword)?.resume(returning: page)
            }

            func execute(keyword: String) async throws -> SearchSubjectsPage {
                if suspendedKeywords.contains(keyword) {
                    startedKeywords.insert(keyword)
                    startedContinuations.removeValue(forKey: keyword)?.resume()
                    return await withCheckedContinuation { continuation in
                        releaseContinuations[keyword] = continuation
                    }
                }

                return SearchSubjectsPage(
                    items: [],
                    suggestions: ["葬送的芙莉莲", "葬送的芙莉莲 第2期"],
                    total: 2,
                    receivedCount: 2
                )
            }
        }

        let database = try AniTVDatabase.makeInMemoryDatabase()
        let coordinator = SearchCoordinator()
        await coordinator.suspend(keyword: "葬送的")

        let store = SearchStore(
            searchExecutor: { keyword, _, _, _, _, _, _ in
                try await coordinator.execute(keyword: keyword)
            },
            defaultDebounceMilliseconds: 0
        )

        store.searchTerm = "葬送"
        store.handleQueryChanged("葬送", database: database)
        while store.isLoading {
            await Task.yield()
        }
        XCTAssertEqual(store.suggestions, ["葬送的芙莉莲", "葬送的芙莉莲 第2期"])

        store.searchTerm = "葬送的"
        store.handleQueryChanged("葬送的", database: database)
        XCTAssertTrue(store.isLoading)
        XCTAssertEqual(store.suggestions, ["葬送的芙莉莲", "葬送的芙莉莲 第2期"])

        await coordinator.waitUntilStarted(keyword: "葬送的")
        XCTAssertTrue(store.isLoading)
        XCTAssertEqual(store.suggestions, ["葬送的芙莉莲", "葬送的芙莉莲 第2期"])

        await coordinator.resume(
            keyword: "葬送的",
            with: SearchSubjectsPage(
                items: [],
                suggestions: ["葬送的芙莉莲"],
                total: 1,
                receivedCount: 1
            )
        )
        while store.isLoading {
            await Task.yield()
        }
        XCTAssertEqual(store.suggestions, ["葬送的芙莉莲"])

        store.searchTerm = ""
        store.handleQueryChanged("", database: database)
        XCTAssertTrue(store.suggestions.isEmpty)
    }

    @MainActor
    func testSearchStoreKeepsSuggestionsAfterSelectingSuggestion() async throws {
        let database = try AniTVDatabase.makeInMemoryDatabase()
        let initialSuggestions = [
            "ちょびっツの「ツ」の字",
            "第十一届东方M-1漫才大赛",
            "编号 11"
        ]

        let store = SearchStore(
            searchExecutor: { keyword, _, _, _, _, _, _ in
                if keyword == "11" {
                    return SearchSubjectsPage(
                        items: [],
                        suggestions: initialSuggestions,
                        total: 3,
                        receivedCount: 3
                    )
                }
                return SearchSubjectsPage(
                    items: [],
                    suggestions: ["其他联想"],
                    total: 0,
                    receivedCount: 0
                )
            },
            defaultDebounceMilliseconds: 0
        )

        store.searchTerm = "11"
        store.handleQueryChanged("11", database: database)
        while store.isLoading {
            await Task.yield()
        }
        XCTAssertEqual(store.suggestions, initialSuggestions)
        XCTAssertEqual(store.activeSuggestionStrings, initialSuggestions)
        XCTAssertFalse(store.isShowingHistorySuggestions)

        // Click suggestion pill; SwiftUI onChange subsequently fires handleQueryChanged with the same text.
        store.handleSuggestionSelected("第十一届东方M-1漫才大赛", database: database)
        store.handleQueryChanged(store.searchTerm, database: database)
        while store.isLoading {
            await Task.yield()
        }

        XCTAssertEqual(store.suggestions, initialSuggestions)
        XCTAssertEqual(store.activeSuggestionStrings, initialSuggestions)
        XCTAssertFalse(store.isShowingHistorySuggestions)
    }

    @MainActor
    func testSearchStoreKeepsSuggestionsWhenSelectingHistoryItem() async throws {
        actor SuspendedExecutor {
            private var startedContinuation: CheckedContinuation<Void, Never>?
            private var releaseContinuation: CheckedContinuation<SearchSubjectsPage, Never>?
            private var started = false

            func waitUntilStarted() async {
                if started { return }
                await withCheckedContinuation { continuation in
                    startedContinuation = continuation
                }
            }

            func resume(with page: SearchSubjectsPage) {
                releaseContinuation?.resume(returning: page)
            }

            func execute() async -> SearchSubjectsPage {
                started = true
                startedContinuation?.resume()
                return await withCheckedContinuation { continuation in
                    releaseContinuation = continuation
                }
            }
        }

        let database = try AniTVDatabase.makeInMemoryDatabase()
        try await AniTVDatabase.recordSearchHistory(
            "孤独摇滚",
            searchedAt: Date(timeIntervalSince1970: 100),
            in: database
        )
        try await AniTVDatabase.recordSearchHistory(
            "芙莉莲",
            searchedAt: Date(timeIntervalSince1970: 200),
            in: database
        )

        let executor = SuspendedExecutor()
        let store = SearchStore(
            searchExecutor: { _, _, _, _, _, _, _ in
                await executor.execute()
            },
            defaultDebounceMilliseconds: 0
        )

        await store.loadHistory(database: database)
        XCTAssertEqual(store.history, ["芙莉莲", "孤独摇滚"])
        XCTAssertEqual(store.activeSuggestionStrings, ["芙莉莲", "孤独摇滚"])
        XCTAssertTrue(store.isShowingHistorySuggestions)

        store.handleSuggestionSelected("芙莉莲", database: database)
        store.handleQueryChanged(store.searchTerm, database: database)
        XCTAssertEqual(store.suggestions, ["芙莉莲", "孤独摇滚"])
        XCTAssertEqual(store.activeSuggestionStrings, ["芙莉莲", "孤独摇滚"])
        XCTAssertTrue(store.isShowingHistorySuggestions)

        await executor.waitUntilStarted()
        XCTAssertEqual(store.suggestions, ["芙莉莲", "孤独摇滚"])
        XCTAssertEqual(store.activeSuggestionStrings, ["芙莉莲", "孤独摇滚"])

        await executor.resume(
            with: SearchSubjectsPage(
                items: [],
                suggestions: ["葬送的芙莉莲"],
                total: 1,
                receivedCount: 1
            )
        )
        while store.isLoading {
            await Task.yield()
        }

        XCTAssertEqual(store.suggestions, ["芙莉莲", "孤独摇滚"])
        XCTAssertEqual(store.activeSuggestionStrings, ["芙莉莲", "孤独摇滚"])
        XCTAssertTrue(store.isShowingHistorySuggestions)
    }

    func testSearchDateFilterDisplayTitlesAndAirDateRanges() {
        let wholeYear = SearchDateFilter(year: 2024, quarter: nil)
        XCTAssertEqual(wholeYear.displayTitle, "2024")
        XCTAssertEqual(wholeYear.airDateFilters, [">=2024-01-01", "<2025-01-01"])

        let q1 = SearchDateFilter(year: 2024, quarter: .q1)
        XCTAssertEqual(q1.displayTitle, "2024 Q1")
        XCTAssertEqual(q1.airDateFilters, [">=2023-12-01", "<2024-03-01"])

        let q2 = SearchDateFilter(year: 2024, quarter: .q2)
        XCTAssertEqual(q2.displayTitle, "2024 Q2")
        XCTAssertEqual(q2.airDateFilters, [">=2024-03-01", "<2024-06-01"])

        let q3 = SearchDateFilter(year: 2024, quarter: .q3)
        XCTAssertEqual(q3.displayTitle, "2024 Q3")
        XCTAssertEqual(q3.airDateFilters, [">=2024-06-01", "<2024-09-01"])

        let q4 = SearchDateFilter(year: 2024, quarter: .q4)
        XCTAssertEqual(q4.displayTitle, "2024 Q4")
        XCTAssertEqual(q4.airDateFilters, [">=2024-09-01", "<2024-12-01"])
    }

    func testSearchDateFilterAvailableYearsAndQuartersExtendToNextQuarter() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(secondsFromGMT: 0))

        func makeDate(year: Int, month: Int, day: Int) throws -> Date {
            try XCTUnwrap(
                calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12))
            )
        }

        // 2026-12-13 (current: 2027 Q1 -> latest: 2027 Q2)
        let dec2026 = try makeDate(year: 2026, month: 12, day: 13)
        let dec2026Years = SearchDateFilter.availableYears(referenceDate: dec2026, calendar: calendar)
        XCTAssertEqual(dec2026Years.first, 2027)
        XCTAssertEqual(dec2026Years.last, 1990)
        XCTAssertEqual(
            SearchDateFilter.availableQuarters(for: 2027, referenceDate: dec2026, calendar: calendar),
            [.q1, .q2]
        )
        XCTAssertEqual(
            SearchDateFilter.availableQuarters(for: 2026, referenceDate: dec2026, calendar: calendar),
            [.q1, .q2, .q3, .q4]
        )

        // 2026-11-15 (current: 2026 Q4 -> latest: 2027 Q1)
        let nov2026 = try makeDate(year: 2026, month: 11, day: 15)
        let nov2026Options = SearchDateFilter.availableYearOptions(referenceDate: nov2026, calendar: calendar)
        XCTAssertEqual(nov2026Options.first, SearchDateYearOption(year: 2027, quarters: [.q1]))
        XCTAssertEqual(
            SearchDateFilter.availableQuarters(for: 2026, referenceDate: nov2026, calendar: calendar),
            [.q1, .q2, .q3, .q4]
        )

        // 2027-01-10 and 2027-02-28 (current: 2027 Q1 -> latest: 2027 Q2)
        for day in [(1, 10), (2, 28)] {
            let date = try makeDate(year: 2027, month: day.0, day: day.1)
            let years = SearchDateFilter.availableYears(referenceDate: date, calendar: calendar)
            XCTAssertEqual(years.first, 2027)
            XCTAssertEqual(
                SearchDateFilter.availableQuarters(for: 2027, referenceDate: date, calendar: calendar),
                [.q1, .q2]
            )
        }

        // 2026-03-01 (current: 2026 Q2 -> latest: 2026 Q3)
        let mar2026 = try makeDate(year: 2026, month: 3, day: 1)
        XCTAssertEqual(
            SearchDateFilter.availableYears(referenceDate: mar2026, calendar: calendar).first,
            2026
        )
        XCTAssertEqual(
            SearchDateFilter.availableQuarters(for: 2026, referenceDate: mar2026, calendar: calendar),
            [.q1, .q2, .q3]
        )
        XCTAssertEqual(
            SearchDateFilter.availableQuarters(for: 2025, referenceDate: mar2026, calendar: calendar),
            [.q1, .q2, .q3, .q4]
        )

        // 2026-06-15 (current: 2026 Q3 -> latest: 2026 Q4)
        let jun2026 = try makeDate(year: 2026, month: 6, day: 15)
        XCTAssertEqual(
            SearchDateFilter.availableYears(referenceDate: jun2026, calendar: calendar).first,
            2026
        )
        XCTAssertEqual(
            SearchDateFilter.availableQuarters(for: 2026, referenceDate: jun2026, calendar: calendar),
            [.q1, .q2, .q3, .q4]
        )

        // 2026-09-01 (current: 2026 Q4 -> latest: 2027 Q1)
        let sep2026 = try makeDate(year: 2026, month: 9, day: 1)
        XCTAssertEqual(
            SearchDateFilter.availableYears(referenceDate: sep2026, calendar: calendar).first,
            2027
        )
        XCTAssertEqual(
            SearchDateFilter.availableQuarters(for: 2027, referenceDate: sep2026, calendar: calendar),
            [.q1]
        )
    }

    func testSearchTagGroupsAndEffectiveNSFWFilter() {
        XCTAssertFalse(SearchTagGroup.allCases.map(\.displayTitle).contains("系列"))
        XCTAssertFalse(SearchTagGroup.availableGroups(for: .off).contains(.rating))
        XCTAssertFalse(SearchTagGroup.availableGroups(for: .blur).contains(.rating))
        XCTAssertTrue(SearchTagGroup.availableGroups(for: .on).contains(.rating))
        XCTAssertEqual(SearchTagGroup.rating.tags, [SearchTagGroup.r18Tag])

        XCTAssertEqual(SearchTagGroup.effectiveNSFWFilter(mode: .off, tags: ["科幻"]), false)
        XCTAssertNil(SearchTagGroup.effectiveNSFWFilter(mode: .blur, tags: ["科幻"]))
        XCTAssertNil(SearchTagGroup.effectiveNSFWFilter(mode: .on, tags: ["科幻"]))
        XCTAssertEqual(SearchTagGroup.effectiveNSFWFilter(mode: .on, tags: ["科幻", "R18"]), true)
    }

    @MainActor
    func testNSFWDisplayModePersistenceInDatabase() async throws {
        let database = try AniTVDatabase.makeInMemoryDatabase()

        var mode = try await AniTVDatabase.nsfwDisplayMode(in: database)
        XCTAssertEqual(mode, .off)

        try await AniTVDatabase.setNSFWDisplayMode(.blur, in: database)
        mode = try await AniTVDatabase.nsfwDisplayMode(in: database)
        XCTAssertEqual(mode, .blur)

        let store = SearchStore(defaultDebounceMilliseconds: 0)
        // Without authenticated profile, SearchStore always stays .off
        await store.loadNSFWMode(database: database)
        XCTAssertEqual(store.nsfwMode, .off)

        // With authenticated profile, SearchStore loads persisted mode
        _ = try await AniTVDatabase.upsertCurrentUserProfile(
            bgmUserID: 12345,
            username: "tester",
            nickname: "Tester",
            avatar: nil,
            accessToken: "token",
            refreshToken: nil,
            tokenType: "Bearer",
            expiresAt: Date().addingTimeInterval(3600),
            in: database
        )
        await store.loadNSFWMode(database: database)
        XCTAssertEqual(store.nsfwMode, .blur)

        try await AniTVDatabase.setNSFWDisplayMode(.on, in: database)
        mode = try await AniTVDatabase.nsfwDisplayMode(in: database)
        XCTAssertEqual(mode, .on)
        await store.loadNSFWMode(database: database)
        XCTAssertEqual(store.nsfwMode, .on)

        // Logout resets persisted mode and store back to .off
        try await AniTVDatabase.logoutCurrentUser(in: database)
        mode = try await AniTVDatabase.nsfwDisplayMode(in: database)
        XCTAssertEqual(mode, .off)
        await store.loadNSFWMode(database: database)
        XCTAssertEqual(store.nsfwMode, .off)
    }

    func testEncodeBangumiSearchSubjectsRequestWithDateAndTags() throws {
        let request = BangumiSearchSubjectsRequest(
            keyword: "",
            sort: .heat,
            filter: BangumiSearchSubjectsFilter(
                type: [2],
                tag: ["科幻", "原创"],
                airDate: SearchDateFilter(year: 2024, quarter: .q1).airDateFilters,
                nsfw: nil
            )
        )

        let data = try JSONEncoder().encode(request)
        let jsonObject = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertEqual(jsonObject["keyword"] as? String, "")
        XCTAssertEqual(jsonObject["sort"] as? String, "heat")

        let filter = try XCTUnwrap(jsonObject["filter"] as? [String: Any])
        XCTAssertEqual(filter["type"] as? [Int], [2])
        XCTAssertEqual(filter["tag"] as? [String], ["科幻", "原创"])
        XCTAssertEqual(filter["air_date"] as? [String], [">=2023-12-01", "<2024-03-01"])
        XCTAssertNil(filter["nsfw"])
    }

    @MainActor
    func testSearchStoreSupportsFilterOnlySearchCacheIsolationAndNSFWChanges() async throws {
        struct CapturedCall: Equatable {
            let keyword: String
            let sort: BangumiSearchSort
            let dateFilter: SearchDateFilter?
            let tags: [String]
            let nsfw: Bool?
        }

        actor CallRecorder {
            private(set) var calls: [CapturedCall] = []

            func record(_ call: CapturedCall) -> SearchSubjectsPage {
                calls.append(call)
                let title = [
                    call.keyword.isEmpty ? "FILTER" : call.keyword,
                    call.dateFilter?.displayTitle ?? "ALL",
                    call.tags.joined(separator: "+"),
                    call.nsfw.map { String($0) } ?? "nil"
                ].joined(separator: "|")
                return SearchSubjectsPage(
                    items: [HomePosterItem(id: calls.count, title: title, posterURL: nil)],
                    suggestions: ["建议词"],
                    total: 1,
                    receivedCount: 1
                )
            }

            func allCalls() -> [CapturedCall] {
                calls
            }
        }

        let database = try AniTVDatabase.makeInMemoryDatabase()
        let recorder = CallRecorder()
        let store = SearchStore(
            searchExecutor: { keyword, sort, dateFilter, tags, nsfw, _, _ in
                await recorder.record(
                    CapturedCall(
                        keyword: keyword,
                        sort: sort,
                        dateFilter: dateFilter,
                        tags: tags,
                        nsfw: nsfw
                    )
                )
            },
            defaultDebounceMilliseconds: 0
        )

        XCTAssertFalse(store.hasActiveSearchCriteria)

        let date2024 = SearchDateFilter(year: 2024, quarter: nil)
        store.selectDateFilter(date2024)
        while store.isLoading {
            await Task.yield()
        }
        XCTAssertTrue(store.hasActiveSearchCriteria)
        XCTAssertEqual(store.results.first?.title, "FILTER|2024||false")

        let date2024Q1 = SearchDateFilter(year: 2024, quarter: .q1)
        store.selectDateFilter(date2024Q1)
        while store.isLoading {
            await Task.yield()
        }
        XCTAssertEqual(store.results.first?.title, "FILTER|2024 Q1||false")

        store.toggleTag("科幻")
        while store.isLoading {
            await Task.yield()
        }
        store.toggleTag("原创")
        while store.isLoading {
            await Task.yield()
        }
        XCTAssertEqual(store.sortedSelectedTags, ["原创", "科幻"])
        XCTAssertEqual(store.results.first?.title, "FILTER|2024 Q1|原创+科幻|false")

        // R18 cannot be selected when NSFW is off
        store.toggleTag("R18")
        XCTAssertFalse(store.selectedTags.contains("R18"))

        // Switching to .on allows selecting R18 and triggers fresh nsfw=true query
        store.applyNSFWMode(.on)
        while store.isLoading {
            await Task.yield()
        }
        XCTAssertEqual(store.results.first?.title, "FILTER|2024 Q1|原创+科幻|nil")

        store.toggleTag("R18")
        while store.isLoading {
            await Task.yield()
        }
        XCTAssertTrue(store.selectedTags.contains("R18"))
        XCTAssertEqual(store.results.first?.title, "FILTER|2024 Q1|R18+原创+科幻|true")

        // Switching to .blur removes R18 tag automatically and switches nsfw=nil
        store.applyNSFWMode(.blur)
        while store.isLoading {
            await Task.yield()
        }
        XCTAssertFalse(store.selectedTags.contains("R18"))
        XCTAssertEqual(store.results.first?.title, "FILTER|2024 Q1|原创+科幻|nil")

        // Clearing tags and date returns to empty idle state
        store.clearTags()
        while store.isLoading {
            await Task.yield()
        }
        store.selectDateFilter(nil)
        XCTAssertFalse(store.hasActiveSearchCriteria)
        XCTAssertTrue(store.results.isEmpty)

        // With keyword active, changing filters preserves suggestions
        store.searchTerm = "物语"
        store.handleQueryChanged("物语", database: database)
        while store.isLoading {
            await Task.yield()
        }
        XCTAssertEqual(store.suggestions, ["建议词"])
        store.selectDateFilter(date2024)
        while store.isLoading {
            await Task.yield()
        }
        XCTAssertEqual(store.suggestions, ["建议词"])

        let recordedCalls = await recorder.allCalls()
        XCTAssertEqual(recordedCalls.count, 9)
    }

    func testRankSortAddsPositiveRankFilterForSearchAndRankingPayloads() throws {
        let searchRankRequest = BangumiRepository.makeSearchSubjectsRequest(
            keyword: "",
            sort: .rank,
            tags: ["奇幻"]
        )
        let searchRankData = try JSONEncoder().encode(searchRankRequest)
        let searchRankJSON = try XCTUnwrap(JSONSerialization.jsonObject(with: searchRankData) as? [String: Any])
        let searchRankFilter = try XCTUnwrap(searchRankJSON["filter"] as? [String: Any])
        XCTAssertEqual(searchRankFilter["rank"] as? [String], [">0"])

        for sort in [BangumiSearchSort.match, .heat, .score] {
            let request = BangumiRepository.makeSearchSubjectsRequest(keyword: "芙莉莲", sort: sort)
            let data = try JSONEncoder().encode(request)
            let json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
            let filter = try XCTUnwrap(json["filter"] as? [String: Any])
            XCTAssertNil(filter["rank"])
        }

        let rankingRankPayload = BangumiRepository.makeRankingSubjectsPayload(
            sort: "rank",
            metaTags: ["TV", " 日本 "],
            airDateConditions: [">=2025-01-01", "<2026-01-01"]
        )
        let rankingRankData = try JSONEncoder().encode(rankingRankPayload)
        let rankingRankJSON = try XCTUnwrap(JSONSerialization.jsonObject(with: rankingRankData) as? [String: Any])
        let rankingRankFilter = try XCTUnwrap(rankingRankJSON["filter"] as? [String: Any])
        XCTAssertEqual(rankingRankFilter["rank"] as? [String], [">0"])
        XCTAssertEqual(rankingRankFilter["meta_tags"] as? [String], ["TV", "日本"])

        for sort in ["score", "heat"] {
            let payload = BangumiRepository.makeRankingSubjectsPayload(sort: sort)
            let data = try JSONEncoder().encode(payload)
            let json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
            let filter = try XCTUnwrap(json["filter"] as? [String: Any])
            XCTAssertNil(filter["rank"])
        }
    }
}
