//
//  AniTVTests.swift
//  AniTVTests
//
//  Created by Feiran Yang on 2026/2/10.
//

import AVFoundation
import CoreMedia
import CryptoKit
import Foundation
import GRDB
import XCTest
@testable import AniTV

final class AniTVTests: XCTestCase {

    func testExample() async throws {
        // Write your test here
    }

    func testTimelineServiceDemo() async throws {
        let database = try AniTVDatabase.makeDefaultDatabase()

        if try await AniTVDatabase.isBangumiDataEmpty(in: database) {
            let release = try await AniTVDatabase.resolveBangumiDataRelease()
            let items = try await AniTVDatabase.downloadBangumiData(from: release.url)
            try await AniTVDatabase.replaceBangumiData(items, version: release.version, in: database)
        }

        let service = TimelineService()
        let timeline = try await service.fetchTimelineMap(
            database: database,
            now: Date(),
            daysBefore: 7,
            daysAfter: 7
        )

        let sortedKeys = timeline.keys.sorted()
        let timeFormatter = DateFormatter()
        timeFormatter.locale = Locale(identifier: "en_US_POSIX")
        timeFormatter.timeZone = .current
        timeFormatter.dateFormat = "HH:mm:ss"

        var orderedEntries: [[String: Any]] = []
        for key in sortedKeys {
            let entries = timeline[key, default: []]
            for entry in entries {
                let formattedTime: String
                if entry.airingTimestamp == .max {
                    formattedTime = "unknown"
                } else {
                    let date = Date(timeIntervalSince1970: TimeInterval(entry.airingTimestamp))
                    formattedTime = timeFormatter.string(from: date)
                }

                orderedEntries.append([
                    "date": key,
                    "time": formattedTime,
                    "airingTimestamp": entry.airingTimestamp,
                    "subjectTitle": entry.subjectTitle,
                    "subjectTitleCN": entry.subjectTitleCN as Any,
                    "episodeSort": entry.episodeSort as Any,
                    "episodeName": entry.episodeName as Any,
                    "episodeNameCN": entry.episodeNameCN as Any,
                    "bangumiID": entry.bangumiID as Any,
                    "anilistID": entry.anilistID as Any,
                    "isAniListMissing": entry.isAniListMissing,
                    "coverImageURL": entry.coverImageURL as Any
                ])
            }
        }

        let payload: [String: Any] = [
            "dayCount": timeline.count,
            "days": sortedKeys,
            "entries": orderedEntries
        ]

        let jsonData = try JSONSerialization.data(
            withJSONObject: payload,
            options: [.prettyPrinted, .sortedKeys]
        )
        if let jsonString = String(data: jsonData, encoding: .utf8) {
            print(jsonString)
        }

        XCTAssertFalse(timeline.isEmpty)
    }

    func testHlsManifestFilterAdDetection() throws {
        // Build simulated low-density playlist with sandwiched ad
        var lines: [String] = [
            "#EXTM3U",
            "#EXT-X-VERSION:3",
            "#EXT-X-TARGETDURATION:5",
            "#EXT-X-MEDIA-SEQUENCE:0"
        ]
        
        // Group 0: 30 segments of 3s = 90s
        for i in 0..<30 {
            lines.append("#EXTINF:3.000000,")
            lines.append("main_seg_\(i).ts")
        }
        
        // Group 1 (Ad): 5 segments of 4s = 20s
        lines.append("#EXT-X-DISCONTINUITY")
        for i in 0..<5 {
            lines.append("#EXTINF:4.000000,")
            lines.append("ad_seg_\(i).ts")
        }
        
        // Group 2: 30 segments of 3s = 90s
        lines.append("#EXT-X-DISCONTINUITY")
        for i in 30..<60 {
            lines.append("#EXTINF:3.000000,")
            lines.append("main_seg_\(i).ts")
        }
        lines.append("#EXT-X-ENDLIST")
        
        let content = lines.joined(separator: "\n")
        let result = HlsManifestFilter.filter(content: content)
        
        XCTAssertEqual(result.status, .filtered)
        XCTAssertEqual(result.removedGroups.count, 1)
        XCTAssertEqual(result.removedGroups.first?.segmentCount, 5)
        XCTAssertFalse(result.content.contains("ad_seg_"))
        XCTAssertTrue(result.content.contains("main_seg_0.ts"))
        XCTAssertTrue(result.content.contains("main_seg_59.ts"))
    }

    func testHlsManifestFilterMasterPlaylistUnsupported() throws {
        let masterContent = """
        #EXTM3U
        #EXT-X-STREAM-INF:PROGRAM-ID=1,BANDWIDTH=800000,RESOLUTION=1080x608
        2000k/hls/index.m3u8
        """
        let result = HlsManifestFilter.filter(content: masterContent)
        XCTAssertEqual(result.status, .unsupported)
        XCTAssertEqual(result.reason, "master_playlist")
    }

    func testHlsManifestFilterLivePlaylistUnsupported() throws {
        let liveContent = """
        #EXTM3U
        #EXT-X-VERSION:3
        #EXTINF:4.0,
        seg1.ts
        #EXT-X-DISCONTINUITY
        #EXTINF:4.0,
        seg2.ts
        """
        let result = HlsManifestFilter.filter(content: liveContent)
        XCTAssertEqual(result.status, .unsupported)
        XCTAssertEqual(result.reason, "live_or_incomplete_playlist")
    }

    func testHlsManifestFilterImplicitIvUnchanged() throws {
        let content = """
        #EXTM3U
        #EXT-X-VERSION:3
        #EXT-X-KEY:METHOD=AES-128,URI="key.bin"
        #EXTINF:100.0,
        main1.ts
        #EXT-X-DISCONTINUITY
        #EXTINF:10.0,
        ad1.ts
        #EXT-X-DISCONTINUITY
        #EXTINF:100.0,
        main2.ts
        #EXT-X-ENDLIST
        """
        let result = HlsManifestFilter.filter(content: content)
        XCTAssertEqual(result.status, .unchanged)
        XCTAssertEqual(result.reason, "encrypted_implicit_iv")
    }

    func testRememberDanmakuStateLogic() async throws {
        // 1. When remember is true, resolve follows lastDanmakuEnabled
        AniTVDatabase.persistDanmakuStateIfRememberEnabled(false, in: nil)
        UserDefaults.standard.set(true, forKey: AniTVDatabase.rememberDanmakuStateSettingKey)
        XCTAssertFalse(AniTVDatabase.resolvedInitialDanmakuEnabled())

        AniTVDatabase.persistDanmakuStateIfRememberEnabled(true, in: nil)
        XCTAssertTrue(AniTVDatabase.resolvedInitialDanmakuEnabled())

        // 2. When remember is false, resolve is always true regardless of last saved state
        AniTVDatabase.persistDanmakuStateIfRememberEnabled(false, in: nil)
        UserDefaults.standard.set(false, forKey: AniTVDatabase.rememberDanmakuStateSettingKey)
        XCTAssertTrue(AniTVDatabase.resolvedInitialDanmakuEnabled())

        // Reset to default
        UserDefaults.standard.set(true, forKey: AniTVDatabase.rememberDanmakuStateSettingKey)
        UserDefaults.standard.set(true, forKey: AniTVDatabase.lastDanmakuEnabledSettingKey)
    }

    func testDanmakuDisplayAreaAndMediaSourceOrderPersistence() async throws {
        let database = try AniTVDatabase.makeDefaultDatabase()
        let previousArea = try await AniTVDatabase.danmakuDisplayArea(in: database)
        let previousOrder = try await AniTVDatabase.mediaSourceOrder(in: database)

        defer {
            Task {
                try? await AniTVDatabase.setDanmakuDisplayArea(previousArea, in: database)
                try? await AniTVDatabase.setMediaSourceOrder(previousOrder, in: database)
            }
        }

        // 1. Danmaku display area persistence to SQLite + UserDefaults
        try await AniTVDatabase.setDanmakuDisplayArea(0.5, in: database)
        let storedArea = try await AniTVDatabase.danmakuDisplayArea(in: database)
        XCTAssertEqual(storedArea, 0.5, accuracy: 0.001)
        XCTAssertEqual(Double(AniTVDatabase.resolvedInitialDanmakuDisplayArea()), 0.5, accuracy: 0.001)

        AniTVDatabase.persistDanmakuDisplayArea(0.25, in: nil)
        XCTAssertEqual(Double(AniTVDatabase.resolvedInitialDanmakuDisplayArea()), 0.25, accuracy: 0.001)

        await AniTVDatabase.syncDanmakuSettingsToUserDefaults(in: database)
        XCTAssertEqual(Double(AniTVDatabase.resolvedInitialDanmakuDisplayArea()), 0.5, accuracy: 0.001)

        // 2. Custom media source order persistence (deduplicated & trimmed)
        try await AniTVDatabase.setMediaSourceOrder([" GiriGiri ", "Alpha", "GiriGiri", "", "Beta"], in: database)
        let storedOrder = try await AniTVDatabase.mediaSourceOrder(in: database)
        XCTAssertEqual(storedOrder, ["GiriGiri", "Alpha", "Beta"])

        try await AniTVDatabase.setMediaSourceOrder([], in: database)
        let clearedOrder = try await AniTVDatabase.mediaSourceOrder(in: database)
        XCTAssertEqual(clearedOrder, [])
    }

    func testPrioritizedMediaSourceConfigsUsesCustomOrder() throws {
        let makeConfig: (String) -> MediaSourceConfig = { name in
            let json = """
            {
              "name": "\(name)",
              "description": "",
              "iconUrl": "",
              "tier": 0,
              "searchConfig": {
                "searchUrl": "https://example.com/?q={keyword}",
                "searchUseOnlyFirstWord": false,
                "searchRemoveSpecial": false,
                "subjectFormatId": "a",
                "channelFormatId": "index-grouped",
                "matchVideo": {
                  "matchVideoUrl": ".*",
                  "cookies": "",
                  "addCookiesToHeader": false,
                  "enableNestedUrl": false
                },
                "filterByEpisodeSort": true,
                "filterBySubjectName": true
              }
            }
            """
            let data = Data(json.utf8)
            let args = try! JSONDecoder().decode(SelectorMediaSourceArguments.self, from: data)
            return MediaSourceConfig(serializedArguments: data, arguments: args)
        }

        let configs = [makeConfig("Alpha"), makeConfig("Beta"), makeConfig("Gamma")]
        let reordered = AnimePlayerContainerView.prioritizedMediaSourceConfigs(configs, customOrder: ["Gamma", "Alpha"])
        XCTAssertEqual(reordered.compactMap { $0.arguments?.name }, ["Gamma", "Alpha", "Beta"])

        let missingOnly = AnimePlayerContainerView.prioritizedMediaSourceConfigs(configs, customOrder: ["Missing"])
        XCTAssertEqual(missingOnly.compactMap { $0.arguments?.name }, ["Alpha", "Beta", "Gamma"])

        let langConfigs = [makeConfig("源A-繁中"), makeConfig("源B-默认"), makeConfig("源C-简中")]
        let langSorted = AnimePlayerContainerView.prioritizedMediaSourceConfigs(langConfigs, customOrder: [])
        XCTAssertEqual(langSorted.compactMap { $0.arguments?.name }, ["源C-简中", "源B-默认", "源A-繁中"])

        let customOverLang = AnimePlayerContainerView.prioritizedMediaSourceConfigs(langConfigs, customOrder: ["源A-繁中"])
        XCTAssertEqual(customOverLang.compactMap { $0.arguments?.name }, ["源A-繁中", "源C-简中", "源B-默认"])
    }

    func testSimplifiedChineseRoutesSortedAboveTraditional() throws {
        XCTAssertLessThan(
            AnimePlayerContainerView.subtitleLanguageSortPriority(text: "简中线路1"),
            AnimePlayerContainerView.subtitleLanguageSortPriority(text: "繁中线路1")
        )
        XCTAssertLessThan(
            AnimePlayerContainerView.subtitleLanguageSortPriority(text: "简日双语"),
            AnimePlayerContainerView.subtitleLanguageSortPriority(text: "繁日双语")
        )
        XCTAssertLessThan(
            AnimePlayerContainerView.subtitleLanguageSortPriority(text: "线路1", subtitleLanguageIds: ["CHS"]),
            AnimePlayerContainerView.subtitleLanguageSortPriority(text: "线路2", subtitleLanguageIds: ["CHT"])
        )
        XCTAssertLessThan(
            AnimePlayerContainerView.subtitleLanguageSortPriority(text: "普通线路"),
            AnimePlayerContainerView.subtitleLanguageSortPriority(text: "繁體路線")
        )
    }

    func testResumePositionPreservesInitialPlayheadBeforeItemReady() throws {
        let saved = CMTime(seconds: 612, preferredTimescale: 600)
        let zero = CMTime.zero

        // When player.currentItem is nil (fresh player), currentTime() is .zero and must NOT wipe saved resume time
        let initialResolved = AnimePlayerContainerView.resolveResumePosition(
            currentItemStatus: nil,
            currentPlayerTime: zero,
            lastPlaybackPosition: saved,
            isApplyingResumeSeek: false
        )
        XCTAssertEqual(initialResolved?.seconds ?? -1, 612, accuracy: 0.01)

        // When currentItem is still .unknown (buffering), saved resume time must still be preserved
        let bufferingResolved = AnimePlayerContainerView.resolveResumePosition(
            currentItemStatus: .unknown,
            currentPlayerTime: zero,
            lastPlaybackPosition: saved,
            isApplyingResumeSeek: false
        )
        XCTAssertEqual(bufferingResolved?.seconds ?? -1, 612, accuracy: 0.01)

        // Once readyToPlay and actively playing (not seeking), current player time takes over
        let livePosition = CMTime(seconds: 745, preferredTimescale: 600)
        let activeResolved = AnimePlayerContainerView.resolveResumePosition(
            currentItemStatus: .readyToPlay,
            currentPlayerTime: livePosition,
            lastPlaybackPosition: saved,
            isApplyingResumeSeek: false
        )
        XCTAssertEqual(activeResolved?.seconds ?? -1, 745, accuracy: 0.01)
    }

    func testSkipDecisionEngineAniSkipAndFallback() throws {
        let exactOP = SkipSegment(kind: .op, startTime: 60, endTime: 150, source: .aniSkip)
        let exactED = SkipSegment(kind: .ed, startTime: 1320, endTime: 1410, source: .aniSkip)
        let exactPlan = EpisodeSkipPlan(op: exactOP, ed: exactED)

        // 1. Prompt mode inside AniSkip OP shows exact prompt
        let opPrompt = SkipDecisionEngine.evaluate(
            currentTime: 70,
            duration: 1420,
            plan: exactPlan,
            mode: .prompt,
            fallbackOPSkipSeconds: 85,
            hasNextEpisode: true,
            skippedKinds: []
        )
        if case .showPrompt(let action) = opPrompt {
            XCTAssertEqual(action.kind, .op)
            XCTAssertEqual(action.source, .aniSkip)
            XCTAssertEqual(action.targetSeconds, 150)
        } else {
            XCTFail("Expected exact OP prompt, got \(opPrompt)")
        }

        // 2. Auto mode inside AniSkip OP auto-skips once, then suppresses
        let opAuto = SkipDecisionEngine.evaluate(
            currentTime: 70,
            duration: 1420,
            plan: exactPlan,
            mode: .auto,
            fallbackOPSkipSeconds: 85,
            hasNextEpisode: true,
            skippedKinds: []
        )
        XCTAssertEqual(opAuto, .autoSkip(exactOP))

        let opAlreadySkipped = SkipDecisionEngine.evaluate(
            currentTime: 70,
            duration: 1420,
            plan: exactPlan,
            mode: .auto,
            fallbackOPSkipSeconds: 85,
            hasNextEpisode: true,
            skippedKinds: [.op]
        )
        XCTAssertEqual(opAlreadySkipped, .none)

        // 3. No fallback skip prompts when AniSkip has no exact match (plan == .empty)
        let emptyOP = SkipDecisionEngine.evaluate(
            currentTime: 25,
            duration: 1420,
            plan: .empty,
            mode: .auto,
            hasNextEpisode: true,
            skippedKinds: []
        )
        XCTAssertEqual(emptyOP, .none)

        let emptyED = SkipDecisionEngine.evaluate(
            currentTime: 1350,
            duration: 1420,
            plan: .empty,
            mode: .prompt,
            hasNextEpisode: true,
            skippedKinds: []
        )
        XCTAssertEqual(emptyED, .none)

        // 4. Off mode returns .none
        let offDecision = SkipDecisionEngine.evaluate(
            currentTime: 70,
            duration: 1420,
            plan: exactPlan,
            mode: .off,
            fallbackOPSkipSeconds: 85,
            hasNextEpisode: true,
            skippedKinds: []
        )
        XCTAssertEqual(offDecision, .none)
    }

    func testSkipDecisionEnginePreSkipCancelPromptAndCancellation() throws {
        let exactOP = SkipSegment(kind: .op, startTime: 60, endTime: 150, source: .aniSkip)
        let exactED = SkipSegment(kind: .ed, startTime: 1320, endTime: 1410, source: .aniSkip)
        let exactPlan = EpisodeSkipPlan(op: exactOP, ed: exactED)

        // Before 10s pre-skip window -> .none
        XCTAssertEqual(
            SkipDecisionEngine.evaluate(
                currentTime: 49.5,
                duration: 1420,
                plan: exactPlan,
                mode: .auto,
                fallbackOPSkipSeconds: 85,
                hasNextEpisode: true,
                skippedKinds: []
            ),
            .none
        )

        // 10s before OP startTime -> "取消跳过" prompt
        let preOPDecision = SkipDecisionEngine.evaluate(
            currentTime: 50.0,
            duration: 1420,
            plan: exactPlan,
            mode: .auto,
            fallbackOPSkipSeconds: 85,
            hasNextEpisode: true,
            skippedKinds: []
        )
        if case .showPrompt(let action) = preOPDecision {
            XCTAssertTrue(action.isCancelSkip)
            XCTAssertEqual(action.kind, .op)
            XCTAssertEqual(action.title, "取消跳过")
        } else {
            XCTFail("Expected pre-OP cancel prompt, got \(preOPDecision)")
        }

        // 10s before ED startTime -> "取消跳过" prompt
        let preEDDecision = SkipDecisionEngine.evaluate(
            currentTime: 1312.0,
            duration: 1420,
            plan: exactPlan,
            mode: .auto,
            fallbackOPSkipSeconds: 85,
            hasNextEpisode: true,
            skippedKinds: []
        )
        if case .showPrompt(let action) = preEDDecision {
            XCTAssertTrue(action.isCancelSkip)
            XCTAssertEqual(action.kind, .ed)
            XCTAssertEqual(action.title, "取消跳过")
        } else {
            XCTFail("Expected pre-ED cancel prompt, got \(preEDDecision)")
        }

        // Cancelled OP suppresses both pre-skip cancel prompt and auto-skip, without suppressing ED
        XCTAssertEqual(
            SkipDecisionEngine.evaluate(
                currentTime: 55.0,
                duration: 1420,
                plan: exactPlan,
                mode: .auto,
                fallbackOPSkipSeconds: 85,
                hasNextEpisode: true,
                skippedKinds: [],
                cancelledKinds: [.op]
            ),
            .none
        )
        XCTAssertEqual(
            SkipDecisionEngine.evaluate(
                currentTime: 70.0,
                duration: 1420,
                plan: exactPlan,
                mode: .auto,
                fallbackOPSkipSeconds: 85,
                hasNextEpisode: true,
                skippedKinds: [],
                cancelledKinds: [.op]
            ),
            .none
        )
        XCTAssertEqual(
            SkipDecisionEngine.evaluate(
                currentTime: 1330.0,
                duration: 1420,
                plan: exactPlan,
                mode: .auto,
                fallbackOPSkipSeconds: 85,
                hasNextEpisode: true,
                skippedKinds: [],
                cancelledKinds: [.op]
            ),
            .autoSkip(exactED)
        )
    }

    func testSkipDecisionEngineLateAniSkipArrivalThresholds() throws {
        let exactOP = SkipSegment(kind: .op, startTime: 60, endTime: 150, source: .aniSkip)
        let exactPlan = EpisodeSkipPlan(op: exactOP, ed: nil)

        // 1. Auto mode, late arrival inside OP with >20s remaining (arrival=120, remaining=30s):
        //    Shows "取消跳过" during [120, 130)
        let lateAutoCancel = SkipDecisionEngine.evaluate(
            currentTime: 120.0,
            duration: 1420,
            plan: exactPlan,
            mode: .auto,
            fallbackOPSkipSeconds: 85,
            hasNextEpisode: true,
            skippedKinds: [],
            aniSkipResolvedPlaybackTime: 120.0
        )
        if case .showPrompt(let action) = lateAutoCancel {
            XCTAssertTrue(action.isCancelSkip)
            XCTAssertEqual(action.kind, .op)
            XCTAssertEqual(action.title, "取消跳过")
        } else {
            XCTFail("Expected cancel prompt on late auto arrival >20s remaining, got \(lateAutoCancel)")
        }

        let lateAutoCountdownMid = SkipDecisionEngine.evaluate(
            currentTime: 129.0,
            duration: 1420,
            plan: exactPlan,
            mode: .auto,
            fallbackOPSkipSeconds: 85,
            hasNextEpisode: true,
            skippedKinds: [],
            aniSkipResolvedPlaybackTime: 120.0
        )
        if case .showPrompt(let action) = lateAutoCountdownMid {
            XCTAssertTrue(action.isCancelSkip)
        } else {
            XCTFail("Expected cancel prompt before 10s countdown expires, got \(lateAutoCountdownMid)")
        }

        //    Once 10s elapse (t >= 130), auto-skips OP
        let lateAutoTriggered = SkipDecisionEngine.evaluate(
            currentTime: 130.0,
            duration: 1420,
            plan: exactPlan,
            mode: .auto,
            fallbackOPSkipSeconds: 85,
            hasNextEpisode: true,
            skippedKinds: [],
            aniSkipResolvedPlaybackTime: 120.0
        )
        XCTAssertEqual(lateAutoTriggered, .autoSkip(exactOP))

        // 2. Auto mode, late arrival inside OP with <=20s remaining (arrival=130, remaining=20s):
        //    Does nothing (neither cancel prompt nor auto-skip)
        XCTAssertEqual(
            SkipDecisionEngine.evaluate(
                currentTime: 130.0,
                duration: 1420,
                plan: exactPlan,
                mode: .auto,
                fallbackOPSkipSeconds: 85,
                hasNextEpisode: true,
                skippedKinds: [],
                aniSkipResolvedPlaybackTime: 130.0
            ),
            .none
        )
        XCTAssertEqual(
            SkipDecisionEngine.evaluate(
                currentTime: 142.0,
                duration: 1420,
                plan: exactPlan,
                mode: .auto,
                fallbackOPSkipSeconds: 85,
                hasNextEpisode: true,
                skippedKinds: [],
                aniSkipResolvedPlaybackTime: 130.0
            ),
            .none
        )

        // 3. Prompt mode, late arrival inside OP with >10s remaining (arrival=139, remaining=11s):
        //    Shows "跳过片头"
        let latePromptShown = SkipDecisionEngine.evaluate(
            currentTime: 139.0,
            duration: 1420,
            plan: exactPlan,
            mode: .prompt,
            fallbackOPSkipSeconds: 85,
            hasNextEpisode: true,
            skippedKinds: [],
            aniSkipResolvedPlaybackTime: 139.0
        )
        if case .showPrompt(let action) = latePromptShown {
            XCTAssertFalse(action.isCancelSkip)
            XCTAssertEqual(action.kind, .op)
            XCTAssertEqual(action.title, "跳过片头")
        } else {
            XCTFail("Expected OP prompt on late prompt arrival >10s remaining, got \(latePromptShown)")
        }

        // 4. Prompt mode, late arrival inside OP with <=10s remaining (arrival=140, remaining=10s):
        //    Does not show
        XCTAssertEqual(
            SkipDecisionEngine.evaluate(
                currentTime: 140.0,
                duration: 1420,
                plan: exactPlan,
                mode: .prompt,
                fallbackOPSkipSeconds: 85,
                hasNextEpisode: true,
                skippedKinds: [],
                aniSkipResolvedPlaybackTime: 140.0
            ),
            .none
        )
    }

    func testSkipDecisionEngineWaitsForAniSkipOrTimeoutBeforeFallback() throws {
        // Before AniSkip finishes or 10s startup cap elapses -> do not show fallback
        XCTAssertEqual(
            SkipDecisionEngine.evaluate(
                currentTime: 20,
                duration: 1420,
                plan: .empty,
                mode: .prompt,
                fallbackOPSkipSeconds: 85,
                hasNextEpisode: true,
                skippedKinds: [],
                hasAniSkipResolvedOrTimedOut: false
            ),
            .none
        )

        // Once AniSkip resolves empty or 10s wait times out -> still .none without fallback
        XCTAssertEqual(
            SkipDecisionEngine.evaluate(
                currentTime: 20,
                duration: 1420,
                plan: .empty,
                mode: .auto,
                hasNextEpisode: true,
                skippedKinds: [],
                hasAniSkipResolvedOrTimedOut: true
            ),
            .none
        )

        let primaryURL = AniSkipService.buildAniSkipURL(malID: 52991, episodeNumber: 1, episodeLength: 1420)
        XCTAssertEqual(
            primaryURL?.absoluteString,
            "https://api.aniskip.com/v2/skip-times/52991/1?types=op&types=ed&types=mixed-op&types=mixed-ed&episodeLength=1420"
        )
        let fallbackURL = AniSkipService.buildAniSkipURL(malID: 52991, episodeNumber: 1, episodeLength: 0)
        XCTAssertEqual(
            fallbackURL?.absoluteString,
            "https://api.aniskip.com/v2/skip-times/52991/1?types=op&types=ed&types=mixed-op&types=mixed-ed&episodeLength=0"
        )
    }

    func testLocalMediaSourceCRUDAndEpisodeMatching() async throws {
        let database = try AniTVDatabase.makeDefaultDatabase()
        let created = try await AniTVDatabase.insertLocalMediaSource(
            name: "测试 NAS",
            kind: .webdav,
            baseURL: "http://192.168.1.99:5244/dav/Anime",
            username: "admin",
            password: "secret",
            in: database
        )
        defer {
            Task {
                try? await AniTVDatabase.deleteLocalMediaSource(id: created.id, in: database)
            }
        }

        let fetched = try await AniTVDatabase.fetchLocalMediaSources(enabledOnly: true, in: database)
        XCTAssertTrue(fetched.contains(where: { $0.id == created.id && $0.name == "测试 NAS" && $0.kind == .webdav }))

        try await AniTVDatabase.setLocalMediaSourceEnabled(id: created.id, isEnabled: false, in: database)
        let enabledOnly = try await AniTVDatabase.fetchLocalMediaSources(enabledOnly: true, in: database)
        XCTAssertFalse(enabledOnly.contains(where: { $0.id == created.id }))

        XCTAssertTrue(LocalMediaServerClient.matchesSubjectTitle("葬送的芙莉莲 (2023)", candidates: ["葬送的芙莉莲"]))
        XCTAssertTrue(LocalMediaServerClient.matchesEpisodeNumber("[Lilith-Raws] Frieren - S01E05 [1080p].mp4", episodeNumber: 5))
        XCTAssertTrue(LocalMediaServerClient.matchesEpisodeNumber("葬送的芙莉莲 第05集.mkv", episodeNumber: 5))
        XCTAssertFalse(LocalMediaServerClient.matchesEpisodeNumber("[Lilith-Raws] Frieren - S01E15 [1080p].mp4", episodeNumber: 5))
    }

    @MainActor
    func testTopShelfEntryAndDeepLinkParsing() throws {
        let entry = TopShelfEntry(
            subjectID: 400602,
            title: "葬送的芙莉莲",
            posterURL: "https://lain.bgm.tv/pic/cover/l/test.jpg",
            epStatus: 14,
            totalEpisodes: 28
        )
        XCTAssertEqual(entry.continueWatchingDisplayTitle, "葬送的芙莉莲 · 第 14 集")
        XCTAssertEqual(entry.effectivePlaybackProgress, 0.5, accuracy: 0.001)

        let coordinator = DeepLinkCoordinator.shared
        coordinator.handle(url: TopShelfSharedStore.detailURL(subjectID: 400602))
        XCTAssertEqual(coordinator.consumePendingAction(), .animeDetail(400602))

        coordinator.handle(url: TopShelfSharedStore.playURL(subjectID: 400602))
        XCTAssertEqual(coordinator.consumePendingAction(), .playAnime(400602))

        coordinator.handle(url: URL(string: "anitv://oauth/bangumi?code=abc")!)
        XCTAssertNil(coordinator.consumePendingAction())

        // Verify TopShelfEntry HTTPS normalization
        let httpEntry = TopShelfEntry(
            subjectID: 123,
            title: "Test",
            posterURL: "http://lain.bgm.tv/pic/cover/l/test.jpg"
        )
        XCTAssertEqual(httpEntry.resolvedPosterURL?.absoluteString, "https://lain.bgm.tv/pic/cover/l/test.jpg")

        // Verify Ranking filter query construction
        var rankingFilter = RankingFilterState()
        rankingFilter.time = .y2025
        rankingFilter.category = "TV"
        rankingFilter.source = "漫画改"
        rankingFilter.genre = "奇幻"
        rankingFilter.region = "日本"
        rankingFilter.audience = "少年向"
        XCTAssertEqual(rankingFilter.airDateConditions, [">=2025-01-01", "<2026-01-01"])
        XCTAssertEqual(rankingFilter.metaTags, ["TV", "漫画改", "奇幻", "日本", "少年向"])
        XCTAssertTrue(rankingFilter.hasActiveFilters)
        rankingFilter.resetFilters()
        XCTAssertFalse(rankingFilter.hasActiveFilters)
        XCTAssertTrue(rankingFilter.metaTags.isEmpty)
        XCTAssertTrue(rankingFilter.airDateConditions.isEmpty)
    }

    func testDanmuAPIURLBuildingAndCommentParsing() throws {
        // 1. Base URL without path + separate token
        let url1 = DanDanPlayAPI.buildEndpointURL(
            baseURL: "https://danmu.example.com",
            token: "87654321",
            apiPath: "/search/episodes",
            queryItems: [URLQueryItem(name: "anime", value: "Frieren")]
        )
        XCTAssertEqual(url1?.absoluteString, "https://danmu.example.com/87654321/api/v2/search/episodes?anime=Frieren")

        // 2. Base URL already containing token path (e.g. /APTX4869) must NOT append default token again
        let urlWithPathToken = DanDanPlayAPI.buildEndpointURL(
            baseURL: "https://danmu.tdhxnp.com/APTX4869",
            token: "87654321",
            apiPath: "/comment/10009",
            queryItems: [URLQueryItem(name: "format", value: "json")]
        )
        XCTAssertEqual(urlWithPathToken?.absoluteString, "https://danmu.tdhxnp.com/APTX4869/api/v2/comment/10009?format=json")

        // 3. Token already embedded in base URL + trailing /api/v2
        let url2 = DanDanPlayAPI.buildEndpointURL(
            baseURL: "http://192.168.1.7:9321/87654321/api/v2/",
            token: "87654321",
            apiPath: "/comment/10001",
            queryItems: [URLQueryItem(name: "format", value: "json")]
        )
        XCTAssertEqual(url2?.absoluteString, "http://192.168.1.7:9321/87654321/api/v2/comment/10001?format=json")

        // 4. Empty token omits token path segment
        let url3 = DanDanPlayAPI.buildEndpointURL(
            baseURL: "192.168.1.7:9321",
            token: "",
            apiPath: "/match"
        )
        XCTAssertEqual(url3?.absoluteString, "http://192.168.1.7:9321/api/v2/match")

        // 5. Title suffix stripping and season disambiguation
        XCTAssertEqual(
            DanDanPlayAPI.stripDanmuAPITitleSuffix("葬送的芙莉莲(2023)【TV动画】from dandan"),
            "葬送的芙莉莲"
        )
        XCTAssertEqual(
            DanDanPlayAPI.stripDanmuAPITitleSuffix("某部动画 (未知)【OVA】from bili"),
            "某部动画"
        )
        let season1 = DanmuAPISearchAnimeItem(
            animeId: 17617,
            animeTitle: "葬送的芙莉莲(2023)【TV动画】from dandan",
            aliases: ["葬送的芙莉莲"],
            type: "tvseries",
            startDate: "2023-09-29T00:00:00",
            episodeCount: 58,
            source: "dandan"
        )
        let season2 = DanmuAPISearchAnimeItem(
            animeId: 18886,
            animeTitle: "葬送的芙莉莲 第二季(2026)【TV动画】from dandan",
            aliases: ["葬送的芙莉莲 第二季"],
            type: "tvseries",
            startDate: "2026-01-16T00:00:00",
            episodeCount: 19,
            source: "dandan"
        )
        XCTAssertGreaterThan(
            DanDanPlayAPI.scoreAnime(season1, query: "葬送的芙莉莲", targetStrings: ["1"], targetYear: 2023),
            DanDanPlayAPI.scoreAnime(season2, query: "葬送的芙莉莲", targetStrings: ["1"], targetYear: 2023)
        )

        // 6. Parse real comment/10009 format + 3-field + 8-field formats
        let parsedReal = DanDanPlayDanmuProvider.parseComment(
            DanDanPlayComment(cid: 1, p: "5.00,2,14463824,[renren]", m: "怎么感觉演的乱七八糟的")
        )
        XCTAssertEqual(parsedReal, ParsedDanDanPlayDanmu(time: 5.0, mode: 2, color: 14463824, userId: "[renren]", text: "怎么感觉演的乱七八糟的"))

        let parsed3 = DanDanPlayDanmuProvider.parseComment(DanDanPlayComment(p: "12.5,1,16777215", m: "hello"))
        XCTAssertEqual(parsed3, ParsedDanDanPlayDanmu(time: 12.5, mode: 1, color: 16777215, userId: "", text: "hello"))

        let parsed8 = DanDanPlayDanmuProvider.parseComment(DanDanPlayComment(p: "45.0,4,25,65280,1700000000,0,abc123,9999", m: "bottom"))
        XCTAssertEqual(parsed8, ParsedDanDanPlayDanmu(time: 45.0, mode: 4, color: 65280, userId: "abc123", text: "bottom"))

        // 7. Flexible JSON decoding when cid/episodeId are string or omitted
        let json = """
        {
          "count": 2,
          "comments": [
            { "p": "1.0,1,16777215", "m": "no cid" },
            { "cid": "42", "p": "2.0,1,16777215,u1", "m": "string cid", "t": 2, "like": 0 }
          ]
        }
        """
        let decoded = try JSONDecoder().decode(DanDanPlayCommentResponse.self, from: Data(json.utf8))
        XCTAssertEqual(decoded.comments.count, 2)
        XCTAssertEqual(decoded.comments[0].cid, 0)
        XCTAssertEqual(decoded.comments[1].cid, 42)
    }

    func testDanDanPlayDualModeResolutionAndOfficialAuth() async throws {
        // 1. Default endpoint constant is empty so unconfigured mode uses official DanDanPlay API
        XCTAssertEqual(AniTVDatabase.defaultDanmuApiBaseURL, "")

        // 2. Mode resolution switches cleanly between official and custom danmu_api
        XCTAssertEqual(DanDanPlayAPI.resolveServerMode(provider: .dandanplay, baseURL: "", token: ""), .official)
        // Selecting official ignores any previously saved custom URL
        XCTAssertEqual(
            DanDanPlayAPI.resolveServerMode(provider: .dandanplay, baseURL: "https://danmu.example.com", token: "abc"),
            .official
        )
        XCTAssertEqual(DanDanPlayAPI.resolveServerMode(provider: .custom, baseURL: "   ", token: "abc"), .official)
        XCTAssertEqual(
            DanDanPlayAPI.resolveServerMode(provider: .custom, baseURL: " https://danmu.example.com ", token: " token123 "),
            .custom(baseURL: "https://danmu.example.com", token: "token123")
        )

        // 3. Official endpoint URL and signPath construction
        let bangumiEndpoint = DanDanPlayAPI.buildOfficialEndpointURL(apiPath: "/bangumi/bgmtv/400602")
        XCTAssertEqual(bangumiEndpoint?.url.absoluteString, "https://api.dandanplay.net/api/v2/bangumi/bgmtv/400602")
        XCTAssertEqual(bangumiEndpoint?.signPath, "/api/v2/bangumi/bgmtv/400602")

        let commentEndpoint = DanDanPlayAPI.buildOfficialEndpointURL(
            apiPath: "/comment/10009",
            queryItems: [
                URLQueryItem(name: "withRelated", value: "true"),
                URLQueryItem(name: "chConvert", value: "1")
            ]
        )
        XCTAssertEqual(
            commentEndpoint?.url.absoluteString,
            "https://api.dandanplay.net/api/v2/comment/10009?withRelated=true&chConvert=1"
        )
        // Signature path must exclude query parameters
        XCTAssertEqual(commentEndpoint?.signPath, "/api/v2/comment/10009")

        // 4. Official SHA256 signature header generation
        let headers = DanDanPlayAPI.generateOfficialAuthHeaders(
            for: "/api/v2/bangumi/bgmtv/400602",
            appId: "testAppId",
            appSecret: "testSecret",
            timestamp: 1700000000
        )
        let expectedDigest = SHA256.hash(data: Data("testAppId1700000000/api/v2/bangumi/bgmtv/400602testSecret".utf8))
        let expectedSignature = Data(expectedDigest).base64EncodedString()
        XCTAssertEqual(headers["X-AppId"], "testAppId")
        XCTAssertEqual(headers["X-Timestamp"], "1700000000")
        XCTAssertEqual(headers["X-Signature"], expectedSignature)
        XCTAssertEqual(headers["Accept"], "application/json")

        // 5. Database + UserDefaults mode switching (official <-> custom provider)
        let database = try AniTVDatabase.makeDefaultDatabase()
        let previousProvider = try await AniTVDatabase.danmakuServerProvider(in: database)
        let previousURL = try await AniTVDatabase.danmuApiBaseURL(in: database)
        let previousToken = try await AniTVDatabase.danmuApiToken(in: database)
        let previousUDProvider = UserDefaults.standard.string(forKey: AniTVDatabase.danmakuServerProviderSettingKey)
        let previousUDURL = UserDefaults.standard.string(forKey: AniTVDatabase.danmuApiBaseURLSettingKey)
        let previousUDToken = UserDefaults.standard.string(forKey: AniTVDatabase.danmuApiTokenSettingKey)

        defer {
            if let previousUDProvider {
                UserDefaults.standard.set(previousUDProvider, forKey: AniTVDatabase.danmakuServerProviderSettingKey)
            } else {
                UserDefaults.standard.removeObject(forKey: AniTVDatabase.danmakuServerProviderSettingKey)
            }
            if let previousUDURL {
                UserDefaults.standard.set(previousUDURL, forKey: AniTVDatabase.danmuApiBaseURLSettingKey)
            } else {
                UserDefaults.standard.removeObject(forKey: AniTVDatabase.danmuApiBaseURLSettingKey)
            }
            if let previousUDToken {
                UserDefaults.standard.set(previousUDToken, forKey: AniTVDatabase.danmuApiTokenSettingKey)
            } else {
                UserDefaults.standard.removeObject(forKey: AniTVDatabase.danmuApiTokenSettingKey)
            }
            Task {
                try? await AniTVDatabase.setDanmakuServerProvider(previousProvider, in: database)
                try? await AniTVDatabase.setDanmuApiBaseURL(previousURL, in: database)
                try? await AniTVDatabase.setDanmuApiToken(previousToken, in: database)
            }
        }

        try await AniTVDatabase.setDanmakuServerProvider(.dandanplay, in: database)
        try await AniTVDatabase.setDanmuApiBaseURL("", in: database)
        try await AniTVDatabase.setDanmuApiToken("", in: database)
        let emptyStoredURL = try await AniTVDatabase.danmuApiBaseURL(in: database)
        let defaultProvider = try await AniTVDatabase.danmakuServerProvider(in: database)
        XCTAssertEqual(emptyStoredURL, "")
        XCTAssertEqual(defaultProvider, .dandanplay)
        XCTAssertEqual(DanDanPlayAPI.resolveServerMode(), .official)

        try await AniTVDatabase.setDanmakuServerProvider(.custom, in: database)
        try await AniTVDatabase.setDanmuApiBaseURL("https://danmu.example.com", in: database)
        try await AniTVDatabase.setDanmuApiToken("secret-token", in: database)
        let customStoredURL = try await AniTVDatabase.danmuApiBaseURL(in: database)
        let customProvider = try await AniTVDatabase.danmakuServerProvider(in: database)
        XCTAssertEqual(customStoredURL, "https://danmu.example.com")
        XCTAssertEqual(customProvider, .custom)
        XCTAssertEqual(
            DanDanPlayAPI.resolveServerMode(),
            .custom(baseURL: "https://danmu.example.com", token: "secret-token")
        )

        // Switching provider back to official preserves saved URL while routing to official mode
        try await AniTVDatabase.setDanmakuServerProvider(.dandanplay, in: database)
        let preservedURL = try await AniTVDatabase.danmuApiBaseURL(in: database)
        XCTAssertEqual(preservedURL, "https://danmu.example.com")
        XCTAssertEqual(DanDanPlayAPI.resolveServerMode(), .official)
    }

    func testAutoSourcePriorityBarrierAndPreemptionPolicy() throws {
        // 1. Higher-priority loading source detection
        XCTAssertFalse(
            AnimePlayerContainerView.hasHigherPriorityLoadingSource(
                before: 0,
                loadingSourceIndices: [0, 1, 2]
            )
        )
        XCTAssertFalse(
            AnimePlayerContainerView.hasHigherPriorityLoadingSource(
                before: 1,
                loadingSourceIndices: [1, 2, 3]
            )
        )
        XCTAssertTrue(
            AnimePlayerContainerView.hasHigherPriorityLoadingSource(
                before: 2,
                loadingSourceIndices: [0, 2, 3]
            )
        )

        // 2. Prefix barrier blocks lower-priority source until higher-priority finishes or 2s timer expires
        XCTAssertFalse(
            AnimePlayerContainerView.shouldStartQueuedAutoPlayback(
                candidateSourceIndex: 2,
                loadingSourceIndices: [0, 3],
                hasPriorityWaitTimedOut: false
            )
        )
        XCTAssertTrue(
            AnimePlayerContainerView.shouldStartQueuedAutoPlayback(
                candidateSourceIndex: 2,
                loadingSourceIndices: [3],
                hasPriorityWaitTimedOut: false
            )
        )
        XCTAssertTrue(
            AnimePlayerContainerView.shouldStartQueuedAutoPlayback(
                candidateSourceIndex: 2,
                loadingSourceIndices: [0, 3],
                hasPriorityWaitTimedOut: true
            )
        )

        // 3. Pre-playback preemption only interrupts unresolved auto attempts from lower-priority sources
        XCTAssertTrue(
            AnimePlayerContainerView.shouldPreemptAutoPlayback(
                activeSourceIndex: 2,
                incomingSourceIndex: 0,
                isAttemptingPlayback: true,
                hasResolvedAutoPlayback: false,
                hasUserSelectedSource: false
            )
        )
        XCTAssertFalse(
            AnimePlayerContainerView.shouldPreemptAutoPlayback(
                activeSourceIndex: 1,
                incomingSourceIndex: 1,
                isAttemptingPlayback: true,
                hasResolvedAutoPlayback: false,
                hasUserSelectedSource: false
            )
        )
        XCTAssertFalse(
            AnimePlayerContainerView.shouldPreemptAutoPlayback(
                activeSourceIndex: 1,
                incomingSourceIndex: 2,
                isAttemptingPlayback: true,
                hasResolvedAutoPlayback: false,
                hasUserSelectedSource: false
            )
        )
        XCTAssertFalse(
            AnimePlayerContainerView.shouldPreemptAutoPlayback(
                activeSourceIndex: 2,
                incomingSourceIndex: 0,
                isAttemptingPlayback: true,
                hasResolvedAutoPlayback: true,
                hasUserSelectedSource: false
            )
        )
        XCTAssertFalse(
            AnimePlayerContainerView.shouldPreemptAutoPlayback(
                activeSourceIndex: 2,
                incomingSourceIndex: 0,
                isAttemptingPlayback: true,
                hasResolvedAutoPlayback: false,
                hasUserSelectedSource: true
            )
        )
        XCTAssertFalse(
            AnimePlayerContainerView.shouldPreemptAutoPlayback(
                activeSourceIndex: 2,
                incomingSourceIndex: 0,
                isAttemptingPlayback: false,
                hasResolvedAutoPlayback: false,
                hasUserSelectedSource: false
            )
        )
    }

    func testSkipOPEDEndOffsetSettingAndTargetResolution() async throws {
        // 1. Default is .before3Seconds (3s before OP/ED end)
        XCTAssertEqual(AniTVDatabase.defaultSkipOPEDEndOffset, .before3Seconds)
        XCTAssertEqual(AniTVDatabase.defaultSkipOPEDEndOffset.rawValue, 3)

        // 2. Database persistence round-trip
        let database = try AniTVDatabase.makeDefaultDatabase()
        let previousOffset = try await AniTVDatabase.skipOPEDEndOffset(in: database)
        let previousUDOffset = UserDefaults.standard.object(forKey: AniTVDatabase.skipOPEDEndOffsetSecondsSettingKey)

        defer {
            if let previousUDOffset {
                UserDefaults.standard.set(previousUDOffset, forKey: AniTVDatabase.skipOPEDEndOffsetSecondsSettingKey)
            } else {
                UserDefaults.standard.removeObject(forKey: AniTVDatabase.skipOPEDEndOffsetSecondsSettingKey)
            }
            Task {
                try? await AniTVDatabase.setSkipOPEDEndOffset(previousOffset, in: database)
            }
        }

        for offset in SkipOPEDEndOffset.allCases {
            try await AniTVDatabase.setSkipOPEDEndOffset(offset, in: database)
            let loaded = try await AniTVDatabase.skipOPEDEndOffset(in: database)
            XCTAssertEqual(loaded, offset)
        }

        // 3. Resolved skip target seconds for OP (60...150) & non-ending ED (1200...1290)
        let exactOP = SkipSegment(kind: .op, startTime: 60, endTime: 150, source: .aniSkip)
        let midED = SkipSegment(kind: .ed, startTime: 1200, endTime: 1290, source: .aniSkip)
        let plan = EpisodeSkipPlan(op: exactOP, ed: midED)

        XCTAssertEqual(
            SkipDecisionEngine.resolvedSkipTargetSeconds(for: exactOP, endOffset: .toEnd, duration: 1420),
            150,
            accuracy: 0.001
        )
        XCTAssertEqual(
            SkipDecisionEngine.resolvedSkipTargetSeconds(for: exactOP, endOffset: .before3Seconds, duration: 1420),
            147,
            accuracy: 0.001
        )
        XCTAssertEqual(
            SkipDecisionEngine.resolvedSkipTargetSeconds(for: exactOP, endOffset: .before5Seconds, duration: 1420),
            145,
            accuracy: 0.001
        )

        if case .showPrompt(let action) = SkipDecisionEngine.evaluate(
            currentTime: 70,
            duration: 1420,
            plan: plan,
            mode: .prompt,
            fallbackOPSkipSeconds: 85,
            hasNextEpisode: true,
            skippedKinds: [],
            endOffset: .before3Seconds
        ) {
            XCTAssertEqual(action.kind, .op)
            XCTAssertEqual(action.targetSeconds ?? -1, 147, accuracy: 0.001)
        } else {
            XCTFail("Expected OP prompt with before3Seconds target")
        }

        if case .showPrompt(let action) = SkipDecisionEngine.evaluate(
            currentTime: 1210,
            duration: 1420,
            plan: plan,
            mode: .prompt,
            fallbackOPSkipSeconds: 85,
            hasNextEpisode: true,
            skippedKinds: [],
            endOffset: .before5Seconds
        ) {
            XCTAssertEqual(action.kind, .ed)
            XCTAssertFalse(action.switchesToNextEpisode)
            XCTAssertEqual(action.targetSeconds ?? -1, 1285, accuracy: 0.001)
        } else {
            XCTFail("Expected mid-episode ED prompt with before5Seconds target")
        }

        // 4. Backward-seek guard: past (targetSeconds - 1.0) must return .none in both prompt and auto modes
        XCTAssertEqual(
            SkipDecisionEngine.evaluate(
                currentTime: 146,
                duration: 1420,
                plan: plan,
                mode: .prompt,
                fallbackOPSkipSeconds: 85,
                hasNextEpisode: true,
                skippedKinds: [],
                endOffset: .before5Seconds
            ),
            .none
        )
        XCTAssertEqual(
            SkipDecisionEngine.evaluate(
                currentTime: 146,
                duration: 1420,
                plan: plan,
                mode: .auto,
                fallbackOPSkipSeconds: 85,
                hasNextEpisode: true,
                skippedKinds: [],
                endOffset: .before5Seconds
            ),
            .none
        )

        // 5. Ending ED near episode end still switches to next episode even with .before5Seconds
        let endingED = SkipSegment(kind: .ed, startTime: 1320, endTime: 1415, source: .aniSkip)
        let endingPlan = EpisodeSkipPlan(op: nil, ed: endingED)
        if case .showPrompt(let action) = SkipDecisionEngine.evaluate(
            currentTime: 1330,
            duration: 1420,
            plan: endingPlan,
            mode: .prompt,
            fallbackOPSkipSeconds: 85,
            hasNextEpisode: true,
            skippedKinds: [],
            endOffset: .before5Seconds
        ) {
            XCTAssertEqual(action.kind, .ed)
            XCTAssertTrue(action.switchesToNextEpisode)
            XCTAssertNil(action.targetSeconds)
        } else {
            XCTFail("Expected ending ED prompt to switch to next episode")
        }
    }

    func testPostAutoSkipUndoActionAndNoReskip() throws {
        XCTAssertEqual(SkipDecisionEngine.postAutoSkipUndoDurationSeconds, 10)

        let exactOP = SkipSegment(kind: .op, startTime: 60, endTime: 150, source: .aniSkip)
        let exactPlan = EpisodeSkipPlan(op: exactOP, ed: nil)

        let undoAction = SkipDecisionEngine.makeUndoAutoSkipAction(
            for: exactOP,
            returnToSeconds: 61.5
        )
        XCTAssertTrue(undoAction.isUndoAutoSkip)
        XCTAssertFalse(undoAction.isCancelSkip)
        XCTAssertEqual(undoAction.kind, .op)
        XCTAssertEqual(undoAction.title, "回退跳过")
        XCTAssertEqual(undoAction.targetSeconds ?? -1, 61.5, accuracy: 0.001)
        XCTAssertFalse(undoAction.switchesToNextEpisode)

        // After user taps undo (recording both skippedKinds and cancelledKinds for .op),
        // returning to 61.5s must not re-trigger auto-skip or prompt again.
        XCTAssertEqual(
            SkipDecisionEngine.evaluate(
                currentTime: 61.5,
                duration: 1420,
                plan: exactPlan,
                mode: .auto,
                hasNextEpisode: true,
                skippedKinds: [.op],
                cancelledKinds: [.op],
                endOffset: .before3Seconds
            ),
            .none
        )
    }

    func testAniSkipEpisodeLengthValidationDowngradeAndBoundaryClamping() async throws {
        // 1. Validate length delta / ratio thresholds
        XCTAssertEqual(
            SkipDecisionEngine.validateEpisodeLength(localDuration: 1440, remoteEpisodeLength: nil),
            .trusted
        )
        XCTAssertEqual(
            SkipDecisionEngine.validateEpisodeLength(localDuration: 1440, remoteEpisodeLength: 1450),
            .trusted
        )
        // Cross-version Netflix (+112s) -> downgrade auto-skip to manual prompt
        XCTAssertEqual(
            SkipDecisionEngine.validateEpisodeLength(localDuration: 1552, remoteEpisodeLength: 1440),
            .downgradeToPrompt
        )
        // Special / double-length episode or short trailer -> reject
        XCTAssertEqual(
            SkipDecisionEngine.validateEpisodeLength(localDuration: 2880, remoteEpisodeLength: 1440),
            .rejected
        )
        XCTAssertEqual(
            SkipDecisionEngine.validateEpisodeLength(localDuration: 300, remoteEpisodeLength: 1440),
            .rejected
        )

        // 2. SkipDecisionEngine behavior under trusted / downgraded / rejected remote length
        let exactOP = SkipSegment(kind: .op, startTime: 60, endTime: 150, source: .aniSkip)

        let trustedPlan = EpisodeSkipPlan(op: exactOP, ed: nil, remoteEpisodeLength: 1450)
        XCTAssertEqual(
            SkipDecisionEngine.evaluate(
                currentTime: 70,
                duration: 1440,
                plan: trustedPlan,
                mode: .auto,
                hasNextEpisode: true,
                skippedKinds: []
            ),
            .autoSkip(exactOP)
        )

        let crossVersionPlan = EpisodeSkipPlan(op: exactOP, ed: nil, remoteEpisodeLength: 1440)
        if case .showPrompt(let action) = SkipDecisionEngine.evaluate(
            currentTime: 70,
            duration: 1552,
            plan: crossVersionPlan,
            mode: .auto,
            hasNextEpisode: true,
            skippedKinds: []
        ) {
            XCTAssertFalse(action.isCancelSkip)
            XCTAssertEqual(action.kind, .op)
            XCTAssertEqual(action.title, "跳过片头")
        } else {
            XCTFail("Expected auto mode to downgrade to prompt on cross-version length delta")
        }

        let rejectedPlan = EpisodeSkipPlan(op: exactOP, ed: nil, remoteEpisodeLength: 1440)
        XCTAssertEqual(
            SkipDecisionEngine.evaluate(
                currentTime: 70,
                duration: 2880,
                plan: rejectedPlan,
                mode: .auto,
                hasNextEpisode: true,
                skippedKinds: []
            ),
            .none
        )
        XCTAssertEqual(
            SkipDecisionEngine.evaluate(
                currentTime: 70,
                duration: 2880,
                plan: rejectedPlan,
                mode: .prompt,
                hasNextEpisode: true,
                skippedKinds: []
            ),
            .none
        )

        // 3. User custom preference bypasses remote length validation
        let customOP = SkipSegment(kind: .op, startTime: 60, endTime: 150, source: .custom)
        let customPlan = EpisodeSkipPlan(op: customOP, ed: nil, remoteEpisodeLength: 1440)
        XCTAssertEqual(
            SkipDecisionEngine.evaluate(
                currentTime: 70,
                duration: 2880,
                plan: customPlan,
                mode: .auto,
                hasNextEpisode: true,
                skippedKinds: []
            ),
            .autoSkip(customOP)
        )

        // 4. ED boundary clamping & out-of-bounds filtering
        let slightlyLongED = SkipSegment(kind: .ed, startTime: 1340, endTime: 1450, source: .aniSkip)
        let clampedPlan = EpisodeSkipPlan(op: nil, ed: slightlyLongED, remoteEpisodeLength: 1450)
        if case .showPrompt(let action) = SkipDecisionEngine.evaluate(
            currentTime: 1350,
            duration: 1420,
            plan: clampedPlan,
            mode: .prompt,
            hasNextEpisode: true,
            skippedKinds: []
        ) {
            XCTAssertEqual(action.kind, .ed)
            XCTAssertTrue(action.switchesToNextEpisode)
        } else {
            XCTFail("Expected clamped ED near episode end to show next-episode prompt")
        }

        let outOfBoundsED = SkipSegment(kind: .ed, startTime: 1420, endTime: 1500, source: .aniSkip)
        let outOfBoundsPlan = EpisodeSkipPlan(op: nil, ed: outOfBoundsED, remoteEpisodeLength: 1500)
        XCTAssertEqual(
            SkipDecisionEngine.evaluate(
                currentTime: 1418,
                duration: 1420,
                plan: outOfBoundsPlan,
                mode: .prompt,
                hasNextEpisode: true,
                skippedKinds: []
            ),
            .none
        )

        // 5. CachedAniSkipEntry SQLite round-trip with remoteEpisodeLength
        let database = try AniTVDatabase.makeDefaultDatabase()
        let syntheticSubjectID = 999_999_001
        let syntheticEpisodeNumber = 1
        defer {
            Task {
                try? await database.write { db in
                    try db.execute(
                        sql: "DELETE FROM \"aniskip_episode_cache\" WHERE \"subject_id\" = ? AND \"episode_number\" = ?",
                        arguments: [syntheticSubjectID, syntheticEpisodeNumber]
                    )
                }
            }
        }

        let entry = CachedAniSkipEntry(
            subjectID: syntheticSubjectID,
            episodeNumber: syntheticEpisodeNumber,
            opStart: 13.0,
            opEnd: 103.0,
            edStart: 1343.9,
            edEnd: 1433.8,
            remoteEpisodeLength: 1548.2601,
            found: true,
            fetchedAt: Date().timeIntervalSince1970
        )
        try await AniTVDatabase.upsertAniSkipEntry(entry, in: database)
        let loaded = try await AniTVDatabase.cachedAniSkipEntry(
            subjectID: syntheticSubjectID,
            episodeNumber: syntheticEpisodeNumber,
            in: database
        )
        XCTAssertNotNil(loaded)
        XCTAssertEqual(loaded?.remoteEpisodeLength ?? -1, 1548.2601, accuracy: 0.0001)
    }

    func testPlayerDebugSnapshotFormatting() throws {
        XCTAssertEqual(PlayerDebugSnapshot.formatBitrateMbps(1_230_000), "1.23 Mbps")
        XCTAssertEqual(PlayerDebugSnapshot.formatBitrateMbps(120_000), "0.12 Mbps")
        XCTAssertEqual(PlayerDebugSnapshot.formatBitrateMbps(0), "N/A")

        XCTAssertEqual(PlayerDebugSnapshot.formatSpeed(114_000), "114 Kbps")
        XCTAssertEqual(PlayerDebugSnapshot.formatSpeed(2_500_000), "2.50 Mbps")
        XCTAssertEqual(PlayerDebugSnapshot.formatSpeed(0), "0 Kbps")

        XCTAssertEqual(PlayerDebugSnapshot.formatBytes(512), "512 B")
        XCTAssertEqual(PlayerDebugSnapshot.formatBytes(514 * 1024), "514 KB")
        XCTAssertEqual(PlayerDebugSnapshot.formatBytes(1_572_864), "1.50 MB")

        let plan = EpisodeSkipPlan(
            op: SkipSegment(kind: .op, startTime: 13.00, endTime: 103.05, source: .aniSkip),
            ed: SkipSegment(kind: .ed, startTime: 1343.90, endTime: 1433.88, source: .aniSkip),
            remoteEpisodeLength: 1548.26
        )
        XCTAssertEqual(
            PlayerDebugSnapshot.formatAniSkipIntervals(plan),
            "OP[13.00, 103.05], ED[1343.90, 1433.88], MATCHED EPISODE LENGTH: 1548.26"
        )
        XCTAssertEqual(PlayerDebugSnapshot.formatAniSkipIntervals(.empty), "NONE")

        XCTAssertEqual(
            PlayerDebugSnapshot.formatSkippedAds(HlsSkippedAdsStats(fragmentCount: 3, durationSeconds: 30.0)),
            "3 (30.00s)"
        )
        XCTAssertEqual(
            PlayerDebugSnapshot.formatSkippedAds(.zero),
            "0 (0.00s)"
        )

        XCTAssertEqual(DanmakuDebugStatus.loading.formattedText, "LOADING")
        XCTAssertEqual(DanmakuDebugStatus.matchMissed.formattedText, "MATCH MISSED")
        XCTAssertEqual(DanmakuDebugStatus.loadFailed.formattedText, "LOAD FAILED")
        XCTAssertEqual(DanmakuDebugStatus.loaded(114).formattedText, "114 LOADED")

        let snapshot = PlayerDebugSnapshot(
            playbackURL: "https://example.xyz/video.m3u8",
            videoFormat: "H264, SDR, BT.709",
            audioFormat: "AAC, 48kHz, STEREO 2.0",
            resolution: "1920x1080@30",
            averageVideoBitrate: "1.23 Mbps",
            averageAudioBitrate: "0.12 Mbps",
            connectionSpeed: "114 Kbps",
            networkActivity: "514 KB",
            bufferHealth: "13.48 s",
            frameDrop: "0 of 114",
            skippedAds: "3 (30.00s)",
            aniSkipIntervals: PlayerDebugSnapshot.formatAniSkipIntervals(plan),
            danmakuStatus: DanmakuDebugStatus.loaded(114).formattedText
        )

        let expectedReport = """
        PLAYBACK URL: https://example.xyz/video.m3u8

        VIDEO FORMAT: H264, SDR, BT.709
        AUDIO FORMAT: AAC, 48kHz, STEREO 2.0
        RESOLUTION: 1920x1080@30
        AVERAGE VIDEO BITRATE: 1.23 Mbps
        AVERAGE AUDIO BITRATE: 0.12 Mbps

        CONNECTION SPEED: 114 Kbps
        NETWORK ACTIVITY: 514 KB
        BUFFER HEALTH: 13.48 s

        FRAME DROP: 0 of 114

        SKIPPED ADS: 3 (30.00s)
        ANISKIP INTERVALS: OP[13.00, 103.05], ED[1343.90, 1433.88], MATCHED EPISODE LENGTH: 1548.26
        DANMAKU STATUS: 114 LOADED
        """
        XCTAssertEqual(snapshot.formattedReport, expectedReport)
    }

    func testLocalMediaSourceUpdateAndSettingsNormalization() async throws {
        let database = try AniTVDatabase.makeDefaultDatabase()
        let created = try await AniTVDatabase.insertLocalMediaSource(
            name: "初始 Emby",
            kind: .emby,
            baseURL: "http://192.168.1.10:8096",
            apiKey: "initial-key",
            isEnabled: false,
            in: database
        )
        defer {
            Task {
                try? await AniTVDatabase.deleteLocalMediaSource(id: created.id, in: database)
            }
        }

        let updated = try await AniTVDatabase.updateLocalMediaSource(
            id: created.id,
            name: "  客厅 Emby  ",
            kind: .emby,
            baseURL: "  http://192.168.1.20:8096  ",
            apiKey: "  updated-key  ",
            in: database
        )
        XCTAssertEqual(updated.id, created.id)
        XCTAssertEqual(updated.name, "客厅 Emby")
        XCTAssertEqual(updated.kind, .emby)
        XCTAssertEqual(updated.baseURL, "http://192.168.1.20:8096")
        XCTAssertEqual(updated.apiKey, "updated-key")
        XCTAssertFalse(updated.isEnabled)

        let allSources = try await AniTVDatabase.fetchLocalMediaSources(enabledOnly: false, in: database)
        XCTAssertTrue(allSources.contains(where: {
            $0.id == created.id &&
            $0.name == "客厅 Emby" &&
            $0.baseURL == "http://192.168.1.20:8096" &&
            $0.apiKey == "updated-key" &&
            !$0.isEnabled
        }))

        XCTAssertEqual(SettingsValueNormalizer.normalizedCompletionThreshold(0.8501), 0.85, accuracy: 0.0001)
        XCTAssertEqual(SettingsValueNormalizer.normalizedCompletionThreshold(0.5), 0.9, accuracy: 0.0001)
        XCTAssertEqual(SettingsValueNormalizer.normalizedDanmakuDisplayArea(0.1252), 0.125, accuracy: 0.0001)
        XCTAssertEqual(SettingsValueNormalizer.normalizedDanmakuDisplayArea(0.33), 1.0, accuracy: 0.0001)
        XCTAssertEqual(SettingsValueNormalizer.normalizedSearchConcurrency(8), 8)
        XCTAssertEqual(SettingsValueNormalizer.normalizedSearchConcurrency(99), 5)
        XCTAssertFalse(SettingsValueNormalizer.canSaveLocalMediaSource(name: "  ", baseURL: "http://127.0.0.1"))
        XCTAssertFalse(SettingsValueNormalizer.canSaveLocalMediaSource(name: "NAS", baseURL: "\n"))
        XCTAssertTrue(SettingsValueNormalizer.canSaveLocalMediaSource(name: "NAS", baseURL: "http://127.0.0.1"))
        XCTAssertEqual(SkipOPEDMode.allCases.map(\.id), ["prompt", "auto", "off"])
    }
}
