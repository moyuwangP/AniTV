//
//  AnimeDetailMetadataBuilderTests.swift
//  AniTVTests
//
//  Created by Codex on 2026/12/01.
//

import Foundation
import XCTest
@testable import AniTV

final class AnimeDetailMetadataBuilderTests: XCTestCase {

    func testDecodeSubjectDetailWithMetaTagsAndMixedInfobox() throws {
        let json = """
        {
          "id": 7843,
          "type": 2,
          "name": "とある魔術の禁書目録Ⅱ",
          "name_cn": "魔法禁书目录 第二季",
          "summary": "学园都市的冒险继续。",
          "nsfw": false,
          "locked": false,
          "date": "2010-10-08",
          "platform": "TV",
          "eps": 24,
          "total_episodes": 24,
          "rating": {
            "rank": 1500,
            "total": 4200,
            "score": 7.5
          },
          "meta_tags": ["科幻", "TV", "日本", "奇幻", "战斗", "小说改"],
          "tags": [
            {"name": "J.C.STAFF", "count": 2449},
            {"name": "禁书目录", "count": 1757},
            {"name": "2010年10月", "count": 1313},
            {"name": "轻小说改", "count": 1262},
            {"name": "炮姐", "count": 1076},
            {"name": "当妈", "count": 815},
            {"name": "魔禁2", "count": 633},
            {"name": "后宫", "count": 500}
          ],
          "infobox": [
            {"key": "动画制作", "value": "J.C.STAFF"},
            {"key": "别名", "value": [{"v": "魔法禁书目录II"}, {"k": "英文", "v": "Index II"}]},
            {"key": "Copyright", "value": "©鎌池和馬/アスキー・メディアワークス/PROJECT-INDEX Ⅱ"}
          ]
        }
        """.data(using: .utf8)!

        let detail = try JSONDecoder().decode(SubjectDetailDTO.self, from: json)
        XCTAssertEqual(detail.id, 7843)
        XCTAssertEqual(detail.metaTags ?? [], ["科幻", "TV", "日本", "奇幻", "战斗", "小说改"])
        XCTAssertEqual(detail.infobox?.count, 3)
        XCTAssertEqual(detail.infobox?[0].displayText, "J.C.STAFF")
        XCTAssertEqual(detail.infobox?[1].displayText, "魔法禁书目录II、Index II")
        XCTAssertEqual(detail.infobox?[2].displayText, "©鎌池和馬/アスキー・メディアワークス/PROJECT-INDEX Ⅱ")
    }

    func testDecodeAndPrepareRelatedSubjects() throws {
        let json = """
        [
          {
            "id": 3559,
            "type": 1,
            "name": "とある魔術の禁書目録",
            "name_cn": "魔法禁书目录",
            "relation": "书籍",
            "images": {
              "large": "https://lain.bgm.tv/pic/cover/l/a.jpg",
              "common": "https://lain.bgm.tv/r/400/pic/cover/l/a.jpg",
              "medium": "https://lain.bgm.tv/r/800/pic/cover/l/a.jpg",
              "small": "https://lain.bgm.tv/r/200/pic/cover/l/a.jpg",
              "grid": "https://lain.bgm.tv/r/100/pic/cover/l/a.jpg"
            }
          },
          {
            "id": 1014,
            "type": 2,
            "name": "とある魔術の禁書目録",
            "name_cn": "魔法禁书目录",
            "relation": "前传",
            "images": {
              "large": "http://lain.bgm.tv/pic/cover/l/b.jpg",
              "common": "http://lain.bgm.tv/r/400/pic/cover/l/b.jpg",
              "medium": "http://lain.bgm.tv/r/800/pic/cover/l/b.jpg",
              "small": "http://lain.bgm.tv/r/200/pic/cover/l/b.jpg",
              "grid": "http://lain.bgm.tv/r/100/pic/cover/l/b.jpg"
            }
          },
          {
            "id": 226540,
            "type": 2,
            "name": "とある魔術の禁書目録Ⅲ",
            "name_cn": "",
            "relation": "续集"
          },
          {
            "id": 1014,
            "type": 2,
            "name": "とある魔術の禁書目録",
            "name_cn": "魔法禁书目录",
            "relation": "前传"
          }
        ]
        """.data(using: .utf8)!

        let decoded = try JSONDecoder().decode([BgmRelatedSubjectDTO].self, from: json)
        let prepared = AnimeDetailMetadataBuilder.prepareRelatedSubjects(decoded)

        XCTAssertEqual(prepared.map(\.id), [1014, 226540, 3559])
        XCTAssertEqual(prepared[0].displayTitle, "魔法禁书目录")
        XCTAssertEqual(prepared[0].posterURL?.absoluteString, "https://lain.bgm.tv/pic/cover/l/b.jpg")
        XCTAssertEqual(prepared[1].displayTitle, "とある魔術の禁書目録Ⅲ")
        XCTAssertEqual(prepared[2].type, 1)
        XCTAssertEqual(prepared[2].relation, "书籍")
    }

    func testLogoBoxSizeAcrossAspectRatios() {
        let horizontal = AnimeDetailMetadataBuilder.logoBoxSize(for: 3.0)
        XCTAssertLessThanOrEqual(horizontal.width, 680)
        XCTAssertLessThanOrEqual(horizontal.height, 220)
        XCTAssertEqual(horizontal.width / horizontal.height, 3.0, accuracy: 0.01)

        let square = AnimeDetailMetadataBuilder.logoBoxSize(for: 1.0)
        XCTAssertLessThanOrEqual(square.width, 440)
        XCTAssertLessThanOrEqual(square.height, 340)
        XCTAssertEqual(square.width, square.height, accuracy: 0.01)

        let vertical = AnimeDetailMetadataBuilder.logoBoxSize(for: 0.6)
        XCTAssertLessThanOrEqual(vertical.width, 340)
        XCTAssertLessThanOrEqual(vertical.height, 400)
        XCTAssertEqual(vertical.width / vertical.height, 0.6, accuracy: 0.01)
    }

    func testHeroCategoryAndGenresText() {
        let subject = SubjectDetailDTO(
            id: 1,
            type: 2,
            name: "Test",
            platform: "TV",
            tags: [
                SubjectTagDTO(count: 100, name: "禁书目录"),
                SubjectTagDTO(count: 80, name: "校园"),
                SubjectTagDTO(count: 60, name: "战斗")
            ],
            metaTags: ["科幻", "TV", "奇幻", "小说改"]
        )

        XCTAssertEqual(
            AnimeDetailMetadataBuilder.heroCategoryAndGenresText(subject: subject),
            "TV · 科幻 · 奇幻"
        )
    }

    func testHasNewEpisodeBadge() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 8 * 3600)!
        let referenceDate = calendar.date(from: DateComponents(year: 2026, month: 12, day: 1, hour: 20))!

        func makeEpisode(id: Int, type: Int = 0, airdate: String) -> BgmEpisodeInfo {
            BgmEpisodeInfo(
                id: id,
                subjectId: 1,
                type: type,
                ep: Double(id),
                sort: Double(id),
                name: "Ep \(id)",
                nameCN: "",
                duration: "",
                durationSeconds: 0,
                airdate: airdate,
                comment: 0,
                desc: "",
                disc: 0
            )
        }

        XCTAssertTrue(
            AnimeDetailMetadataBuilder.hasNewEpisodeBadge(
                episodes: [makeEpisode(id: 1, airdate: "2026-11-28")],
                referenceDate: referenceDate,
                calendar: calendar
            )
        )
        XCTAssertFalse(
            AnimeDetailMetadataBuilder.hasNewEpisodeBadge(
                episodes: [makeEpisode(id: 2, airdate: "2026-11-20")],
                referenceDate: referenceDate,
                calendar: calendar
            )
        )
        XCTAssertFalse(
            AnimeDetailMetadataBuilder.hasNewEpisodeBadge(
                episodes: [makeEpisode(id: 3, airdate: "2026-12-08")],
                referenceDate: referenceDate,
                calendar: calendar
            )
        )
        XCTAssertFalse(
            AnimeDetailMetadataBuilder.hasNewEpisodeBadge(
                episodes: [makeEpisode(id: 4, airdate: "")],
                referenceDate: referenceDate,
                calendar: calendar
            )
        )
    }

    func testFormatEpisodeAirdateAndCleanSynopsis() {
        XCTAssertEqual(AnimeDetailMetadataBuilder.formatEpisodeAirdate("2010-10-08"), "2010 年 10 月 08 日")
        XCTAssertEqual(AnimeDetailMetadataBuilder.formatEpisodeAirdate(""), "")
        XCTAssertEqual(AnimeDetailMetadataBuilder.formatEpisodeAirdate("invalid"), "")

        let rawSynopsis = "第一段剧情。\r\n第二句剧情。\r\n\r\n脚本：赤星政尚\r\nコンテ・演出：中津環\r\n総作画監督：木本茂樹"
        XCTAssertEqual(
            AnimeDetailMetadataBuilder.cleanedEpisodeSynopsis(rawSynopsis),
            "第一段剧情。 第二句剧情。"
        )
    }

    func testBuildInfoItemsAndTagGroups() {
        let subject = SubjectDetailDTO(
            id: 7843,
            type: 2,
            name: "とある魔術の禁書目録Ⅱ",
            nameCN: "魔法禁书目录 第二季",
            date: "2010-10-08",
            platform: "TV",
            eps: 24,
            totalEpisodes: 24,
            tags: [
                SubjectTagDTO(count: 2449, name: "J.C.STAFF"),
                SubjectTagDTO(count: 1757, name: "禁书目录"),
                SubjectTagDTO(count: 1313, name: "2010年10月"),
                SubjectTagDTO(count: 1262, name: "轻小说改"),
                SubjectTagDTO(count: 1076, name: "炮姐"),
                SubjectTagDTO(count: 815, name: "当妈"),
                SubjectTagDTO(count: 633, name: "魔禁2"),
                SubjectTagDTO(count: 500, name: "校园"),
                SubjectTagDTO(count: 450, name: "超能力"),
                SubjectTagDTO(count: 300, name: "后宫")
            ],
            metaTags: ["科幻", "TV", "日本", "奇幻", "战斗", "小说改"],
            infobox: [
                SubjectInfoboxItemDTO(key: "动画制作", value: .string("J.C.STAFF")),
                SubjectInfoboxItemDTO(key: "Copyright", value: .string("©PROJECT-INDEX Ⅱ"))
            ]
        )

        let infoItems = AnimeDetailMetadataBuilder.buildInfoItems(subject: subject, episodesCount: 24)
        XCTAssertEqual(
            infoItems,
            [
                DetailInfoRowItem(id: "releaseDate", title: "发行时间", value: "2010 年"),
                DetailInfoRowItem(id: "episodes", title: "集数", value: "24集"),
                DetailInfoRowItem(id: "region", title: "出品地区", value: "日本"),
                DetailInfoRowItem(id: "studio", title: "动画制作", value: "J.C.STAFF"),
                DetailInfoRowItem(id: "copyright", title: "Copyright", value: "©PROJECT-INDEX Ⅱ")
            ]
        )

        let tagGroups = AnimeDetailMetadataBuilder.buildTagGroups(subject: subject)
        XCTAssertEqual(tagGroups.map(\.id), ["genre", "source", "setting", "other"])
        XCTAssertFalse(tagGroups.contains { $0.id == "emotion" })
        XCTAssertEqual(tagGroups.first(where: { $0.id == "genre" })?.value, "科幻、奇幻、战斗、校园、后宫")
        XCTAssertEqual(tagGroups.first(where: { $0.id == "source" })?.value, "小说改")
        XCTAssertEqual(tagGroups.first(where: { $0.id == "setting" })?.value, "超能力")
        XCTAssertEqual(tagGroups.first(where: { $0.id == "other" })?.value, "禁书目录、轻小说改、炮姐、当妈、魔禁2")
    }

    func testBuildCommentsShelfLayoutAndFormatting() throws {
        let json = """
        [
          {"id": 1, "rate": 8, "comment": "one", "updatedAt": 1764676680, "type": 2, "user": {"id": 10, "username": "u1", "nickname": "U1"}},
          {"id": 2, "rate": 9, "comment": "two", "updatedAt": 1764675300, "type": 2, "user": {"id": 11, "username": "u2", "nickname": "U2"}},
          {"id": 3, "rate": 7, "comment": "three", "updatedAt": 1764670000, "type": 3, "user": {"id": 12, "username": "u3", "nickname": "U3"}},
          {"id": 4, "rate": 6, "comment": "four", "updatedAt": 1764660000, "type": 2, "user": {"id": 13, "username": "u4", "nickname": "U4"}}
        ]
        """.data(using: .utf8)!
        let decoded = try JSONDecoder().decode([BgmSubjectCommentDTO].self, from: json)

        let fewLayout = AnimeDetailMetadataBuilder.buildCommentsShelfLayout(
            comments: Array(decoded.prefix(3)),
            totalCount: 3,
            availableWidth: 1760,
            cardHeight: 230,
            spacing: 44
        )
        XCTAssertEqual(fewLayout.displayedComments.count, 3)
        XCTAssertFalse(fewLayout.showsAllCommentsCard)

        let fullLayout = AnimeDetailMetadataBuilder.buildCommentsShelfLayout(
            comments: decoded,
            totalCount: 1125,
            availableWidth: 1760,
            cardHeight: 230,
            spacing: 44
        )
        XCTAssertEqual(fullLayout.displayedComments.map(\.id), [1, 2, 3])
        XCTAssertTrue(fullLayout.showsAllCommentsCard)
        XCTAssertEqual(fullLayout.allCommentsCardWidth, 230)
        XCTAssertEqual(fullLayout.commentCardWidth, 466)
        XCTAssertEqual(
            fullLayout.commentCardWidth * 3 + fullLayout.allCommentsCardWidth + 44 * 3,
            1760,
            accuracy: 0.01
        )

        let utc8 = TimeZone(secondsFromGMT: 8 * 3600)!
        XCTAssertEqual(
            AnimeDetailMetadataBuilder.formatCommentDateTime(1764676680, timeZone: utc8),
            "2025-12-02 19:58"
        )
        XCTAssertEqual(
            AnimeDetailMetadataBuilder.formatCommentDate(1764676680, timeZone: utc8),
            "2025-12-02"
        )
    }

    func testShouldDisplayEpisodesSectionHidesSingleEpisodeSubject() {
        func makeEpisode(_ id: Int) -> BgmEpisodeInfo {
            BgmEpisodeInfo(
                id: id,
                subjectId: 1,
                type: 0,
                ep: Double(id),
                sort: Double(id),
                name: "Ep \(id)",
                nameCN: "",
                duration: "1h46m",
                durationSeconds: 6360,
                airdate: "",
                comment: 0,
                desc: "",
                disc: 0
            )
        }

        let movieCN = SubjectDetailDTO(id: 160209, type: 2, name: "君の名は。", platform: "剧场版", eps: 1, totalEpisodes: 1)
        let movieEN = SubjectDetailDTO(id: 311, type: 2, name: "千と千尋の神隠し", platform: "movie", eps: 1, totalEpisodes: 1)
        let tvSingle = SubjectDetailDTO(id: 101, type: 2, name: "TV Show", platform: "TV", eps: 1, totalEpisodes: 1)
        let ovaSingle = SubjectDetailDTO(id: 102, type: 2, name: "OVA Show", platform: "OVA", eps: 1, totalEpisodes: 1)
        let tvMulti = SubjectDetailDTO(id: 103, type: 2, name: "TV Multi", platform: "TV", eps: 12, totalEpisodes: 12)

        XCTAssertFalse(AnimeDetailMetadataBuilder.shouldDisplayEpisodesSection(subject: movieCN, episodes: [makeEpisode(1)], isEpisodesLoading: false))
        XCTAssertFalse(AnimeDetailMetadataBuilder.shouldDisplayEpisodesSection(subject: movieEN, episodes: [makeEpisode(1)], isEpisodesLoading: false))
        XCTAssertFalse(AnimeDetailMetadataBuilder.shouldDisplayEpisodesSection(subject: tvSingle, episodes: [makeEpisode(1)], isEpisodesLoading: false))
        XCTAssertFalse(AnimeDetailMetadataBuilder.shouldDisplayEpisodesSection(subject: ovaSingle, episodes: [makeEpisode(1)], isEpisodesLoading: false))
        XCTAssertFalse(AnimeDetailMetadataBuilder.shouldDisplayEpisodesSection(subject: tvSingle, episodes: [], isEpisodesLoading: true))
        XCTAssertFalse(AnimeDetailMetadataBuilder.shouldDisplayEpisodesSection(subject: movieCN, episodes: [], isEpisodesLoading: false))
        XCTAssertTrue(AnimeDetailMetadataBuilder.shouldDisplayEpisodesSection(subject: movieCN, episodes: [makeEpisode(1), makeEpisode(2)], isEpisodesLoading: false))
        XCTAssertTrue(AnimeDetailMetadataBuilder.shouldDisplayEpisodesSection(subject: tvMulti, episodes: [], isEpisodesLoading: true))
        XCTAssertTrue(AnimeDetailMetadataBuilder.shouldDisplayEpisodesSection(subject: nil, episodes: [], isEpisodesLoading: true))
    }
}
