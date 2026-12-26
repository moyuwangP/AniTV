//
//  EpisodeDetailMetadataBuilderTests.swift
//  AniTVTests
//
//  Created by Codex on 2026/12/26.
//

import Foundation
import XCTest
@testable import AniTV

final class EpisodeDetailMetadataBuilderTests: XCTestCase {

    private func makeEpisode(
        id: Int = 48238,
        subjectId: Int = 7843,
        ep: Double = 1,
        sort: Double = 13,
        name: String = "8月31日(さいごのひ)",
        nameCN: String = "8月31日(最后之日)",
        duration: String = "00:23:45",
        durationSeconds: Int = 1425,
        airdate: String = "2026-12-20",
        comment: Int = 29,
        desc: String = "剧情正文。\n\n脚本：赤星政尚"
    ) -> BgmEpisodeInfo {
        BgmEpisodeInfo(
            id: id,
            subjectId: subjectId,
            type: 0,
            ep: ep,
            sort: sort,
            name: name,
            nameCN: nameCN,
            duration: duration,
            durationSeconds: durationSeconds,
            airdate: airdate,
            comment: comment,
            desc: desc,
            disc: 0
        )
    }

    func testBackdropPriorityAndCropFlag() {
        let still = URL(string: "https://image.tmdb.org/t/p/w780/still.jpg")!
        let backdrop = URL(string: "https://image.tmdb.org/t/p/w1280/backdrop.jpg")!
        let poster = URL(string: "https://lain.bgm.tv/pic/cover/l/poster.jpg")!

        let r1 = EpisodeDetailMetadataBuilder.resolveBackdrop(
            stillURL: still, subjectBackdropURL: backdrop, bgmPosterURL: poster
        )
        XCTAssertEqual(r1, EpisodeBackdropResolution(url: still, needsBGMCrop: false))

        let r2 = EpisodeDetailMetadataBuilder.resolveBackdrop(
            stillURL: nil, subjectBackdropURL: backdrop, bgmPosterURL: poster
        )
        XCTAssertEqual(r2, EpisodeBackdropResolution(url: backdrop, needsBGMCrop: false))

        let r3 = EpisodeDetailMetadataBuilder.resolveBackdrop(
            stillURL: nil, subjectBackdropURL: nil, bgmPosterURL: poster
        )
        XCTAssertEqual(r3, EpisodeBackdropResolution(url: poster, needsBGMCrop: true))

        let r4 = EpisodeDetailMetadataBuilder.resolveBackdrop(
            stillURL: nil, subjectBackdropURL: nil, bgmPosterURL: nil
        )
        XCTAssertEqual(r4, EpisodeBackdropResolution(url: nil, needsBGMCrop: false))
    }

    func testEpisodeDisplayTitleAndSynopsisFormatting() {
        XCTAssertEqual(
            EpisodeDetailMetadataBuilder.episodeDisplayTitle(episode: makeEpisode()),
            "8月31日(最后之日)"
        )
        XCTAssertEqual(
            EpisodeDetailMetadataBuilder.episodeDisplayTitle(episode: makeEpisode(name: "Original Title", nameCN: "  ")),
            "Original Title"
        )
        XCTAssertEqual(
            EpisodeDetailMetadataBuilder.episodeDisplayTitle(episode: makeEpisode(ep: 3, sort: 15, name: "", nameCN: "")),
            "第 3 集"
        )

        XCTAssertEqual(
            EpisodeDetailMetadataBuilder.heroSynopsis(from: "剧情正文。\n\n脚本：赤星政尚"),
            "剧情正文。"
        )
        XCTAssertEqual(EpisodeDetailMetadataBuilder.heroSynopsis(from: "  \n "), "暂无简介")
        XCTAssertEqual(
            EpisodeDetailMetadataBuilder.fullSynopsis(from: "剧情正文。\r\n\r\n脚本：赤星政尚"),
            "剧情正文。\n\n脚本：赤星政尚"
        )
        XCTAssertEqual(EpisodeDetailMetadataBuilder.fullSynopsis(from: ""), "暂无简介")
    }

    func testDurationFormatting() {
        XCTAssertEqual(EpisodeDetailMetadataBuilder.formatDuration(rawDuration: "00:23:45", durationSeconds: 1425), "00:23:45")
        XCTAssertEqual(EpisodeDetailMetadataBuilder.formatDuration(rawDuration: "23:45", durationSeconds: 0), "00:23:45")
        XCTAssertEqual(EpisodeDetailMetadataBuilder.formatDuration(rawDuration: "1:2:3", durationSeconds: 0), "01:02:03")
        XCTAssertEqual(EpisodeDetailMetadataBuilder.formatDuration(rawDuration: "24m", durationSeconds: 1440), "00:24:00")
        XCTAssertEqual(EpisodeDetailMetadataBuilder.formatDuration(rawDuration: "", durationSeconds: 3723), "01:02:03")
        XCTAssertNil(EpisodeDetailMetadataBuilder.formatDuration(rawDuration: "   ", durationSeconds: 0))
    }

    func testBuildInfoItemsReplacesReleaseDateAndEpisodesWithAirdateAndDuration() {
        let subjectInfoItems = [
            DetailInfoRowItem(id: "releaseDate", title: "发行时间", value: "2026 年"),
            DetailInfoRowItem(id: "episodes", title: "集数", value: "24集"),
            DetailInfoRowItem(id: "region", title: "出品地区", value: "日本"),
            DetailInfoRowItem(id: "studio", title: "动画制作", value: "J.C.STAFF"),
            DetailInfoRowItem(id: "copyright", title: "Copyright", value: "©PROJECT-INDEX II")
        ]

        let full = EpisodeDetailMetadataBuilder.buildInfoItems(
            episode: makeEpisode(),
            inheritedItems: subjectInfoItems
        )
        XCTAssertEqual(
            full,
            [
                DetailInfoRowItem(id: "airdate", title: "首播时间", value: "2026-12-20"),
                DetailInfoRowItem(id: "duration", title: "时长", value: "00:23:45"),
                DetailInfoRowItem(id: "region", title: "出品地区", value: "日本"),
                DetailInfoRowItem(id: "studio", title: "动画制作", value: "J.C.STAFF"),
                DetailInfoRowItem(id: "copyright", title: "Copyright", value: "©PROJECT-INDEX II")
            ]
        )

        let minimal = EpisodeDetailMetadataBuilder.buildInfoItems(
            episode: makeEpisode(duration: "", durationSeconds: 0, airdate: "  "),
            inheritedItems: [
                DetailInfoRowItem(id: "releaseDate", title: "发行时间", value: "2026 年"),
                DetailInfoRowItem(id: "studio", title: "动画制作", value: "   ")
            ]
        )
        XCTAssertTrue(minimal.isEmpty)
    }

    func testWatchedStateAndPlayButtonTitle() {
        // Unwatched
        XCTAssertFalse(EpisodeDetailMetadataBuilder.isEffectivelyWatched(isRemoteWatched: false, localResumeSeconds: 0))
        XCTAssertEqual(EpisodeDetailMetadataBuilder.playButtonTitle(localResumeSeconds: 0), "立刻播放")
        XCTAssertEqual(EpisodeDetailMetadataBuilder.watchedButtonSystemImage(isEffectivelyWatched: false), "circle.dotted")

        // Partially watched (even if remote was previously marked watched)
        XCTAssertFalse(EpisodeDetailMetadataBuilder.isEffectivelyWatched(isRemoteWatched: true, localResumeSeconds: 420))
        XCTAssertFalse(EpisodeDetailMetadataBuilder.isEffectivelyWatched(isRemoteWatched: false, localResumeSeconds: 420))
        XCTAssertEqual(EpisodeDetailMetadataBuilder.playButtonTitle(localResumeSeconds: 420), "继续播放")
        XCTAssertEqual(EpisodeDetailMetadataBuilder.watchedButtonSystemImage(isEffectivelyWatched: false), "circle.dotted")

        // Fully watched with no local resume position
        XCTAssertTrue(EpisodeDetailMetadataBuilder.isEffectivelyWatched(isRemoteWatched: true, localResumeSeconds: 0))
        XCTAssertEqual(EpisodeDetailMetadataBuilder.playButtonTitle(localResumeSeconds: 0), "立刻播放")
        XCTAssertEqual(EpisodeDetailMetadataBuilder.watchedButtonSystemImage(isEffectivelyWatched: true), "checkmark")
    }

    func testDecodeEpisodeCommentsAndPrepareComments() throws {
        let json = """
        [
          {
            "id": 8476,
            "mainID": 48238,
            "creatorID": 1465,
            "relatedID": 0,
            "createdAt": 1286272859,
            "content": "avfun上面看到了先行版，index还是崩掉了 T T",
            "state": 0,
            "replies": [
              {"id": 8480, "mainID": 48238, "creatorID": 2, "relatedID": 8476, "createdAt": 1286273000, "content": "回复内容", "state": 0},
              {"id": 8481, "mainID": 48238, "creatorID": 3, "relatedID": 8476, "createdAt": 1286273100, "content": "已删", "state": 6}
            ],
            "user": {"id": 1465, "username": "1465", "nickname": "我不存在"}
          },
          {
            "id": 8490,
            "mainID": 48238,
            "creatorID": 9,
            "relatedID": 0,
            "createdAt": 1286290000,
            "content": "   ",
            "state": 0,
            "replies": []
          },
          {
            "id": 8491,
            "mainID": 48238,
            "creatorID": 10,
            "relatedID": 0,
            "createdAt": 1286280000,
            "content": "较新的有效评论",
            "state": 0,
            "replies": []
          }
        ]
        """.data(using: .utf8)!

        let decoded = try JSONDecoder().decode([BgmEpisodeCommentDTO].self, from: json)
        let prepared = CharacterDetailMetadataBuilder.prepareComments(decoded)
        XCTAssertEqual(prepared.map(\.id), [8491, 8476])
        XCTAssertEqual(prepared[1].authorDisplayName, "我不存在")
        XCTAssertEqual(prepared[1].visibleReplies.map(\.id), [8480])
    }
}
