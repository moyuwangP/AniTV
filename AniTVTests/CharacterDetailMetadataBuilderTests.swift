//
//  CharacterDetailMetadataBuilderTests.swift
//  AniTVTests
//
//  Created by Codex on 2026/12/26.
//

import Foundation
import XCTest
@testable import AniTV

final class CharacterDetailMetadataBuilderTests: XCTestCase {

    func testDecodeCharacterDetailAndInfoboxColumns() throws {
        let json = """
        {
          "id": 3498,
          "name": "上条当麻",
          "nameCN": "上条当麻",
          "role": 1,
          "infobox": [
            {"key": "简体中文名", "values": [{"v": "上条当麻"}]},
            {"key": "别名", "values": [
              {"v": "", "k": "第二中文名"},
              {"v": "上条当麻", "k": "日文名"},
              {"v": "かみじょとうま", "k": "纯假名"},
              {"v": "Kamijou Touma", "k": "罗马字"}
            ]},
            {"key": "性别", "values": [{"v": "男"}]},
            {"key": "生日", "values": [{"v": "1月~2月之间"}]},
            {"key": "血型", "values": [{"v": ""}]},
            {"key": "身高", "values": [{"v": "168cm"}]},
            {"key": "超能力等级", "values": [{"v": "0"}]},
            {"key": "技能", "values": [{"v": "幻想杀手、先兆预知、嘴炮、友情破颜拳"}]},
            {"key": "星座", "values": [{"v": "水瓶座"}]}
          ],
          "info": "性别 男",
          "summary": "高中1年级生，拥有能消除一切异能之力的右手。",
          "comment": 131,
          "collects": 354,
          "lock": false,
          "redirect": 0,
          "nsfw": false,
          "images": {
            "large": "http://lain.bgm.tv/pic/crt/l/aa/bb/3498.jpg",
            "medium": "http://lain.bgm.tv/r/200/pic/crt/l/aa/bb/3498.jpg",
            "small": "http://lain.bgm.tv/r/100/pic/crt/l/aa/bb/3498.jpg",
            "grid": "http://lain.bgm.tv/r/100x100/pic/crt/l/aa/bb/3498.jpg"
          }
        }
        """.data(using: .utf8)!

        let detail = try JSONDecoder().decode(BgmCharacterDetailDTO.self, from: json)
        XCTAssertEqual(detail.id, 3498)
        XCTAssertEqual(detail.displayName, "上条当麻")
        XCTAssertEqual(detail.portraitURL?.absoluteString, "https://lain.bgm.tv/pic/crt/l/aa/bb/3498.jpg")

        let columns = CharacterDetailMetadataBuilder.buildInfoboxColumns(from: detail.infobox)
        XCTAssertEqual(columns.left.map(\.title), ["别名", "生日", "超能力等级", "星座"])
        XCTAssertEqual(columns.right.map(\.title), ["性别", "身高", "技能"])
        XCTAssertEqual(columns.left[0].value, "上条当麻、かみじょとうま、Kamijou Touma")
        XCTAssertEqual(columns.right[1].value, "168cm")

        // Verify nameCN fallback to name
        let fallbackDetail = BgmCharacterDetailDTO(id: 1, name: "インデックス", nameCN: "  ")
        XCTAssertEqual(fallbackDetail.displayName, "インデックス")
    }

    func testDecodeCastsFilterAnimeOnlyAndGroupByRole() throws {
        let json = """
        {
          "data": [
            {
              "subject": {
                "id": 1001,
                "name": "とある魔術の禁書目録",
                "nameCN": "魔法禁书目录",
                "type": 2,
                "series": false,
                "info": "",
                "metaTags": [],
                "rating": {"rank": 100, "count": [1,2,3,4,5,6,7,8,9,10], "score": 7.8, "total": 1000},
                "locked": false,
                "nsfw": false,
                "images": {
                  "large": "http://lain.bgm.tv/pic/cover/l/1001.jpg",
                  "common": "http://lain.bgm.tv/r/400/pic/cover/l/1001.jpg",
                  "medium": "http://lain.bgm.tv/r/200/pic/cover/l/1001.jpg",
                  "small": "http://lain.bgm.tv/r/100/pic/cover/l/1001.jpg",
                  "grid": "http://lain.bgm.tv/r/100x100/pic/cover/l/1001.jpg"
                }
              },
              "casts": [
                {
                  "person": {
                    "id": 4052,
                    "name": "阿部敦",
                    "nameCN": "",
                    "type": 1,
                    "info": "",
                    "career": ["seiyu"],
                    "comment": 1,
                    "lock": false,
                    "nsfw": false
                  },
                  "relation": 0,
                  "summary": ""
                }
              ],
              "type": 1
            },
            {
              "subject": {
                "id": 1001,
                "name": "重複アニメ",
                "nameCN": "重复动画",
                "type": 2,
                "series": false,
                "info": "",
                "metaTags": [],
                "rating": {"rank": 100, "count": [], "score": 7.8, "total": 1000},
                "locked": false,
                "nsfw": false
              },
              "casts": [],
              "type": 1
            },
            {
              "subject": {
                "id": 2001,
                "name": "とある魔術の禁書目録 小説",
                "nameCN": "轻小说",
                "type": 1,
                "series": true,
                "info": "",
                "metaTags": [],
                "rating": {"rank": 0, "count": [], "score": 0, "total": 0},
                "locked": false,
                "nsfw": false
              },
              "casts": [],
              "type": 1
            },
            {
              "subject": {
                "id": 3001,
                "name": "Game Title",
                "nameCN": "游戏",
                "type": 4,
                "series": false,
                "info": "",
                "metaTags": [],
                "rating": {"rank": 0, "count": [], "score": 0, "total": 0},
                "locked": false,
                "nsfw": false
              },
              "casts": [],
              "type": 2
            },
            {
              "subject": {
                "id": 4001,
                "name": "とある科学の超電磁砲 OVA",
                "nameCN": "",
                "type": 2,
                "series": false,
                "info": "",
                "metaTags": [],
                "rating": {"rank": 0, "count": [], "score": 0, "total": 0},
                "locked": false,
                "nsfw": false
              },
              "casts": [],
              "type": 3
            },
            {
              "subject": {
                "id": 5001,
                "name": "Real Drama",
                "nameCN": "三次元",
                "type": 6,
                "series": false,
                "info": "",
                "metaTags": [],
                "rating": {"rank": 0, "count": [], "score": 0, "total": 0},
                "locked": false,
                "nsfw": false
              },
              "casts": [],
              "type": 2
            }
          ],
          "total": 6
        }
        """.data(using: .utf8)!

        let decoded = try JSONDecoder().decode(BgmPagedResponse<BgmCharacterSubjectDTO>.self, from: json)
        let sections = CharacterDetailMetadataBuilder.prepareAppearanceSections(from: decoded.data)

        // Supporting (type=2) has only non-anime subjects, so it must be omitted.
        XCTAssertEqual(sections.map(\.role), [.main, .cameo])
        XCTAssertEqual(sections.map(\.title), ["主角", "客串"])
        XCTAssertEqual(sections[0].items.count, 1)
        XCTAssertEqual(sections[0].items[0].subjectID, 1001)
        XCTAssertEqual(sections[0].items[0].displayTitle, "魔法禁书目录")
        XCTAssertEqual(sections[0].items[0].posterURL?.absoluteString, "https://lain.bgm.tv/pic/cover/l/1001.jpg")
        XCTAssertEqual(sections[0].items[0].castSubtitle, "CV 阿部敦")

        // Cameo falls back to original name and tolerates missing images.
        XCTAssertEqual(sections[1].items[0].subjectID, 4001)
        XCTAssertEqual(sections[1].items[0].displayTitle, "とある科学の超電磁砲 OVA")
        XCTAssertNil(sections[1].items[0].posterURL)
        XCTAssertEqual(sections[1].items[0].castSubtitle, "")
    }

    func testFormatCastSubtitleAllRelationEnums() {
        func makeCast(id: Int, name: String, nameCN: String = "", relation: Int) -> BgmCharacterCastDTO {
            BgmCharacterCastDTO(
                person: BgmSlimPersonDTO(id: id, name: name, nameCN: nameCN),
                relation: relation
            )
        }

        // Single enum mapping verification (0...6)
        XCTAssertEqual(CharacterDetailMetadataBuilder.formatCastSubtitle([makeCast(id: 1, name: "P0", relation: 0)]), "CV P0")
        XCTAssertEqual(CharacterDetailMetadataBuilder.formatCastSubtitle([makeCast(id: 1, name: "P1", relation: 1)]), "配音 P1")
        XCTAssertEqual(CharacterDetailMetadataBuilder.formatCastSubtitle([makeCast(id: 1, name: "P2", relation: 2)]), "演员 P2")
        XCTAssertEqual(CharacterDetailMetadataBuilder.formatCastSubtitle([makeCast(id: 1, name: "P3", relation: 3)]), "中配 P3")
        XCTAssertEqual(CharacterDetailMetadataBuilder.formatCastSubtitle([makeCast(id: 1, name: "P4", relation: 4)]), "日配 P4")
        XCTAssertEqual(CharacterDetailMetadataBuilder.formatCastSubtitle([makeCast(id: 1, name: "P5", relation: 5)]), "英配 P5")
        XCTAssertEqual(CharacterDetailMetadataBuilder.formatCastSubtitle([makeCast(id: 1, name: "P6", relation: 6)]), "韩配 P6")

        // Unknown raw value fallback
        XCTAssertEqual(CharacterDetailMetadataBuilder.formatCastSubtitle([makeCast(id: 1, name: "PX", relation: 99)]), "配音 PX")

        // Strict mapping order 0 -> 1 -> 2 -> 3 -> 4 -> 5 -> 6, picking only the single first person
        let mixedWithCV = [
            makeCast(id: 1, name: "中配甲", relation: 3),
            makeCast(id: 2, name: "俳優", nameCN: "演员乙", relation: 2),
            makeCast(id: 3, name: "阿部敦", relation: 0),
            makeCast(id: 4, name: "替补CV", relation: 0)
        ]
        XCTAssertEqual(CharacterDetailMetadataBuilder.formatCastSubtitle(mixedWithCV), "CV 阿部敦")

        let mixedDubActor = [
            makeCast(id: 1, name: "EN VA", relation: 5),
            makeCast(id: 2, name: "Actor A", relation: 2),
            makeCast(id: 3, name: "Dub A", relation: 1),
            makeCast(id: 4, name: "Dub B", relation: 1)
        ]
        XCTAssertEqual(CharacterDetailMetadataBuilder.formatCastSubtitle(mixedDubActor), "配音 Dub A")

        // Empty & blank person names
        XCTAssertEqual(CharacterDetailMetadataBuilder.formatCastSubtitle([]), "")
        XCTAssertEqual(
            CharacterDetailMetadataBuilder.formatCastSubtitle([
                makeCast(id: 1, name: "   ", nameCN: "", relation: 0),
                makeCast(id: 2, name: "韩配甲", relation: 6)
            ]),
            "韩配 韩配甲"
        )
    }

    func testDecodeRelationsIncludingSpoilerAndDeduplication() throws {
        let json = """
        {
          "data": [
            {
              "character": {"id": 19078, "name": "鳴護アリサ", "nameCN": "鸣护艾丽莎", "role": 1, "info": "", "comment": 0, "lock": false, "nsfw": false},
              "relation": {"id": 2002, "cn": "朋友", "desc": ""},
              "spoiler": false,
              "ended": false,
              "comment": ""
            },
            {
              "character": {"id": 19078, "name": "鳴護アリサ", "nameCN": "鸣护艾丽莎", "role": 1, "info": "", "comment": 0, "lock": false, "nsfw": false},
              "relation": {"id": 2002, "cn": "朋友", "desc": ""},
              "spoiler": false,
              "ended": false,
              "comment": ""
            },
            {
              "character": {"id": 99999, "name": "Hidden Boss", "nameCN": "", "role": 1, "info": "", "comment": 0, "lock": false, "nsfw": false},
              "relation": {"id": 2099, "cn": "宿敌", "desc": ""},
              "spoiler": true,
              "ended": false,
              "comment": ""
            }
          ],
          "total": 3
        }
        """.data(using: .utf8)!

        let decoded = try JSONDecoder().decode(BgmPagedResponse<BgmCharacterRelationDTO>.self, from: json)
        let prepared = CharacterDetailMetadataBuilder.prepareRelations(decoded.data)

        XCTAssertEqual(prepared.count, 2)
        XCTAssertEqual(prepared[0].character.displayName, "鸣护艾丽莎")
        XCTAssertEqual(prepared[0].relation.cn, "朋友")
        XCTAssertFalse(prepared[0].spoiler)

        XCTAssertEqual(prepared[1].character.displayName, "Hidden Boss")
        XCTAssertEqual(prepared[1].relation.cn, "宿敌")
        XCTAssertTrue(prepared[1].spoiler)
    }

    func testDecodeCommentsFilterStateAndSortDescending() throws {
        let json = """
        [
          {
            "id": 1,
            "mainID": 3498,
            "creatorID": 10,
            "relatedID": 0,
            "createdAt": 1700000100,
            "content": "较早的评论",
            "state": 0,
            "user": {"id": 10, "username": "u1", "nickname": "用户1"},
            "replies": [
              {"id": 11, "mainID": 3498, "creatorID": 11, "relatedID": 1, "createdAt": 1700000200, "content": "有效回复", "state": 0},
              {"id": 12, "mainID": 3498, "creatorID": 12, "relatedID": 1, "createdAt": 1700000300, "content": "已删除回复", "state": 6},
              {"id": 13, "mainID": 3498, "creatorID": 13, "relatedID": 1, "createdAt": 1700000400, "content": "   ", "state": 0}
            ]
          },
          {
            "id": 2,
            "mainID": 3498,
            "creatorID": 20,
            "relatedID": 0,
            "createdAt": 1700005000,
            "content": "",
            "state": 6,
            "replies": []
          },
          {
            "id": 3,
            "mainID": 3498,
            "creatorID": 30,
            "relatedID": 0,
            "createdAt": 1700004000,
            "content": "   ",
            "state": 0,
            "replies": []
          },
          {
            "id": 4,
            "mainID": 3498,
            "creatorID": 40,
            "relatedID": 0,
            "createdAt": 1700003000,
            "content": "最新的评论",
            "state": 0,
            "replies": []
          }
        ]
        """.data(using: .utf8)!

        let decoded = try JSONDecoder().decode([BgmCharacterCommentDTO].self, from: json)
        let prepared = CharacterDetailMetadataBuilder.prepareComments(decoded)

        XCTAssertEqual(prepared.map(\.id), [4, 1])
        XCTAssertEqual(prepared[0].authorDisplayName, "匿名用户")
        XCTAssertEqual(prepared[1].authorDisplayName, "用户1")
        XCTAssertEqual(prepared[1].visibleReplies.map(\.id), [11])
    }

    func testCommentsShelfLayout() {
        let comments = (1...5).map { idx in
            BgmCharacterCommentDTO(id: idx, createdAt: 1700000000 + idx, content: "comment \(idx)")
        }

        let few = CharacterDetailMetadataBuilder.buildCommentsShelfLayout(
            comments: Array(comments.prefix(3)),
            totalCount: 3,
            availableWidth: 1760,
            cardHeight: 230,
            spacing: 44
        )
        XCTAssertEqual(few.displayedComments.count, 3)
        XCTAssertFalse(few.showsAllCommentsCard)

        let full = CharacterDetailMetadataBuilder.buildCommentsShelfLayout(
            comments: comments,
            totalCount: 1125,
            availableWidth: 1760,
            cardHeight: 230,
            spacing: 44
        )
        XCTAssertEqual(full.displayedComments.map(\.id), [1, 2, 3])
        XCTAssertTrue(full.showsAllCommentsCard)
        XCTAssertEqual(full.allCommentsCardWidth, 230)
        XCTAssertEqual(full.commentCardWidth, 466)
        XCTAssertEqual(full.commentCardWidth * 3 + full.allCommentsCardWidth + 44 * 3, 1760, accuracy: 0.01)
    }

    func testFormatBioPreviewInlineMoreAndTruncation() {
        let empty = CharacterDetailMetadataBuilder.formatBioPreview(summary: "  \n ", maxWidth: 820)
        XCTAssertEqual(empty.bodyText, "暂无简介")
        XCTAssertEqual(empty.suffixText, "")
        XCTAssertFalse(empty.isTruncated)

        let short = CharacterDetailMetadataBuilder.formatBioPreview(
            summary: "高中1年级生，拥有幻想杀手。",
            maxWidth: 820,
            fontSize: 24,
            maxLines: 4,
            moreText: "更多"
        )
        XCTAssertEqual(short.bodyText, "高中1年级生，拥有幻想杀手。")
        XCTAssertEqual(short.suffixText, "")
        XCTAssertFalse(short.isTruncated)

        let longSummary = String(repeating: "高中1年级生，拥有能消除一切异能之力的右手幻想杀手。由于机器无法测量被当作LV0无能力者。", count: 8)
        let truncated = CharacterDetailMetadataBuilder.formatBioPreview(
            summary: longSummary,
            maxWidth: 820,
            fontSize: 24,
            maxLines: 4,
            moreText: "更多"
        )
        XCTAssertTrue(truncated.isTruncated)
        XCTAssertTrue(truncated.bodyText.hasSuffix("..."))
        XCTAssertEqual(truncated.suffixText, "更多")
        XCTAssertLessThan(truncated.bodyText.count, longSummary.count)
    }

    func testTrailingFocusGuideWidthForShortAndFullShelves() {
        // Character 20134 on 1920pt tvOS (availableWidth = 1760): 主角(1), 配角(3), 客串(2), 关联角色(7)
        XCTAssertEqual(
            CharacterDetailMetadataBuilder.trailingFocusGuideWidth(
                itemCount: 1, itemWidth: 258, spacing: 40, availableWidth: 1760
            ),
            1502
        )
        XCTAssertEqual(
            CharacterDetailMetadataBuilder.trailingFocusGuideWidth(
                itemCount: 3, itemWidth: 258, spacing: 40, availableWidth: 1760
            ),
            906
        )
        XCTAssertEqual(
            CharacterDetailMetadataBuilder.trailingFocusGuideWidth(
                itemCount: 2, itemWidth: 258, spacing: 40, availableWidth: 1760
            ),
            1204
        )
        XCTAssertEqual(
            CharacterDetailMetadataBuilder.trailingFocusGuideWidth(
                itemCount: 7, itemWidth: 224, spacing: 50, availableWidth: 1760
            ),
            0
        )
        XCTAssertEqual(
            CharacterDetailMetadataBuilder.trailingFocusGuideWidth(
                itemCount: 0, itemWidth: 258, spacing: 40, availableWidth: 1760
            ),
            0
        )
    }
}
