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
            searchExecutor: { keyword, _, _, _ in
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
            searchExecutor: { keyword, _, _, _ in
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
            searchExecutor: { _, _, _, _ in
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
}
