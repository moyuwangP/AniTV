//
//  BangumiP1MigrationTests.swift
//  AniTVTests
//
//  Created by Codex on 2026/12/26.
//

import Foundation
import XCTest
@testable import AniTV

final class BangumiP1MigrationTests: XCTestCase {

    func testDecodeP1SubjectAndConvertToDetailAndUserCollection() throws {
        let json = """
        {
          "id": 7843,
          "type": 2,
          "name": "とある魔術の禁書目録Ⅱ",
          "nameCN": "魔法禁书目录 第二季",
          "summary": "学园都市的冒险继续。",
          "info": "24话 / 2010年10月8日",
          "nsfw": false,
          "locked": false,
          "airtime": {"date": "2010-10-08", "year": 2010, "month": 10, "weekday": 5},
          "platform": {"id": 1, "type": "TV", "typeCN": "TV", "alias": "tv"},
          "images": {
            "large": "https://lain.bgm.tv/pic/cover/l/7843.jpg",
            "common": "https://lain.bgm.tv/r/400/pic/cover/l/7843.jpg",
            "medium": "https://lain.bgm.tv/r/200/pic/cover/l/7843.jpg",
            "small": "https://lain.bgm.tv/r/100/pic/cover/l/7843.jpg",
            "grid": "https://lain.bgm.tv/r/100x100/pic/cover/l/7843.jpg"
          },
          "volumes": 0,
          "eps": 24,
          "rating": {"rank": 4460, "count": [40,32,94,335,1028,4017,5084,1825,347,247], "score": 6.65, "total": 13049},
          "collection": {"1": 100, "2": 200, "3": 50},
          "tags": [{"name": "J.C.STAFF", "count": 2458}],
          "metaTags": ["科幻", "TV", "日本"],
          "infobox": [
            {"key": "动画制作", "values": [{"v": "J.C.STAFF"}]},
            {"key": "别名", "values": [{"v": "Index II"}, {"k": "中文", "v": "魔禁2"}]}
          ],
          "interest": {
            "id": 54186547,
            "rate": 8,
            "type": 3,
            "comment": "不错",
            "tags": ["科幻"],
            "epStatus": 12,
            "volStatus": 0,
            "private": true,
            "updatedAt": 1700000000
          }
        }
        """.data(using: .utf8)!

        let dto = try JSONDecoder().decode(BgmP1SubjectDTO.self, from: json)
        let detail = dto.toSubjectDetailDTO()

        XCTAssertEqual(detail.id, 7843)
        XCTAssertEqual(detail.nameCN, "魔法禁书目录 第二季")
        XCTAssertEqual(detail.date, "2010-10-08")
        XCTAssertEqual(detail.platform, "TV")
        XCTAssertNil(detail.volumes)
        XCTAssertEqual(detail.eps, 24)
        XCTAssertEqual(detail.totalEpisodes, 24)
        XCTAssertEqual(detail.metaTags, ["科幻", "TV", "日本"])
        XCTAssertEqual(detail.infobox?.count, 2)
        XCTAssertEqual(detail.infobox?[0].displayText, "J.C.STAFF")
        XCTAssertEqual(detail.infobox?[1].displayText, "Index II、魔禁2")
        XCTAssertEqual(detail.rating.score, 6.65, accuracy: 0.001)

        let collection = try XCTUnwrap(dto.toUserSubjectCollectionDTO())
        XCTAssertEqual(collection.subjectID, 7843)
        XCTAssertEqual(collection.type, 3)
        XCTAssertEqual(collection.rate, 8)
        XCTAssertEqual(collection.epStatus, 12)
        XCTAssertEqual(collection.comment, "不错")
        XCTAssertTrue(collection.isPrivate)
        XCTAssertEqual(collection.subject?.collectionTotal, 350)
        XCTAssertEqual(collection.updatedAt, "2023-11-14T22:13:20Z")
    }

    func testDecodeP1EpisodeAndConvertToEpisodeInfoAndCollection() throws {
        XCTAssertEqual(BgmP1ValueParser.parseDurationSeconds("00:23:40"), 1420)
        XCTAssertEqual(BgmP1ValueParser.parseDurationSeconds("23:40"), 1420)
        XCTAssertEqual(BgmP1ValueParser.parseDurationSeconds("24m"), 1440)
        XCTAssertEqual(BgmP1ValueParser.parseDurationSeconds("1h2m3s"), 3723)
        XCTAssertEqual(BgmP1ValueParser.parseDurationSeconds(""), 0)

        let json = """
        {
          "data": [
            {
              "id": 48238,
              "subjectID": 7843,
              "sort": 1,
              "type": 0,
              "disc": 0,
              "name": "8月31日(さいごのひ)",
              "nameCN": "8月31日(最后之日)",
              "duration": "00:23:40",
              "airdate": "2010-10-08",
              "comment": 37,
              "desc": "剧情简介",
              "collection": {"status": 2, "updatedAt": 1791712183}
            },
            {
              "id": 48239,
              "subjectID": 7843,
              "sort": 2,
              "type": 0,
              "disc": 0,
              "name": "Episode 2",
              "nameCN": "",
              "duration": "24m",
              "airdate": "2010-10-15",
              "comment": 10,
              "desc": ""
            }
          ],
          "total": 24
        }
        """.data(using: .utf8)!

        let response = try JSONDecoder().decode(BgmPagedResponse<BgmP1EpisodeDTO>.self, from: json)
        XCTAssertEqual(response.total, 24)
        let ep0 = response.data[0].toEpisodeInfo()
        XCTAssertEqual(ep0.id, 48238)
        XCTAssertEqual(ep0.subjectId, 7843)
        XCTAssertEqual(ep0.ep, 1)
        XCTAssertEqual(ep0.sort, 1)
        XCTAssertEqual(ep0.durationSeconds, 1420)

        let col0 = try XCTUnwrap(response.data[0].toUserEpisodeCollectionDTO())
        XCTAssertEqual(col0.type, 2)
        XCTAssertEqual(col0.updatedAt, 1791712183)
        XCTAssertNil(response.data[1].toUserEpisodeCollectionDTO())
    }

    func testDecodeP1RelationsCharactersAndStaffConversion() throws {
        let relationJSON = """
        {
          "subject": {"id": 3559, "name": "とある魔術の禁書目録", "nameCN": "魔法禁书目录", "type": 1, "info": "", "locked": false, "nsfw": false, "rating": {"rank": 0, "score": 0, "total": 0}},
          "relation": {"id": 1, "cn": "改编", "en": "Adaptation", "jp": ""},
          "order": 0
        }
        """.data(using: .utf8)!
        let relation = try JSONDecoder().decode(BgmP1SubjectRelationDTO.self, from: relationJSON).toRelatedSubjectDTO()
        XCTAssertEqual(relation.id, 3559)
        XCTAssertEqual(relation.relation, "改编")

        let charJSON = """
        {
          "character": {"id": 3498, "name": "上条当麻", "nameCN": "上条当麻", "role": 1, "info": "", "comment": 0, "lock": false, "nsfw": false},
          "casts": [
            {"person": {"id": 100, "name": "Dubber", "nameCN": "中配", "type": 1, "info": "", "career": [], "comment": 0, "lock": false, "nsfw": false}, "relation": 3, "summary": ""},
            {"person": {"id": 5015, "name": "阿部敦", "nameCN": "", "type": 1, "info": "", "career": ["seiyu"], "comment": 0, "lock": false, "nsfw": false}, "relation": 0, "summary": ""}
          ],
          "type": 1,
          "order": 0
        }
        """.data(using: .utf8)!
        let character = try JSONDecoder().decode(BgmP1SubjectCharacterDTO.self, from: charJSON).toRelatedCharacterDTO()
        XCTAssertEqual(character.id, 3498)
        XCTAssertEqual(character.relation, "主角")
        XCTAssertEqual(character.primaryActorName, "阿部敦")

        let positionJSON = """
        [
          {
            "position": {"id": 23, "cn": "助理制片人", "en": "Assistant Producer", "jp": ""},
            "staffs": [
              {"person": {"id": 95767, "name": "梅澤勝路", "nameCN": "梅泽胜路", "type": 1, "info": "", "career": ["producer"], "comment": 0, "lock": false, "nsfw": false}, "summary": "", "appearEps": ""}
            ]
          },
          {
            "position": {"id": 53, "cn": "助理制片人", "en": "Assistant Producer", "jp": ""},
            "staffs": [
              {"person": {"id": 95767, "name": "梅澤勝路", "nameCN": "梅泽胜路", "type": 1, "info": "", "career": ["producer"], "comment": 0, "lock": false, "nsfw": false}, "summary": "", "appearEps": ""},
              {"person": {"id": 95768, "name": "小池経利", "nameCN": "小池经利", "type": 1, "info": "", "career": ["producer"], "comment": 0, "lock": false, "nsfw": false}, "summary": "", "appearEps": ""}
            ]
          }
        ]
        """.data(using: .utf8)!
        let positions = try JSONDecoder().decode([BgmP1SubjectPositionDTO].self, from: positionJSON)
        let staff = positions.flatMap { $0.toRelatedPersonDTOs() }
        XCTAssertEqual(staff.count, 3)
        XCTAssertEqual(staff.map(\.name), ["梅泽胜路", "梅泽胜路", "小池经利"])
        XCTAssertEqual(staff.map(\.relation), ["助理制片人", "助理制片人", "助理制片人"])
        XCTAssertEqual(staff.map(\.positionID), [23, 53, 53])
        XCTAssertEqual(staff.map(\.uniqueKey), ["23-95767", "53-95767", "53-95768"])
        XCTAssertEqual(Set(staff.map(\.uniqueKey)).count, 3)
    }

    func testDecodeP1SearchSubjectAndInfoDateExtraction() throws {
        XCTAssertEqual(BgmP1ValueParser.extractDateFromSubjectInfo("24话 / 2008年10月4日 / 錦織博"), "2008-10-04")
        XCTAssertEqual(BgmP1ValueParser.extractDateFromSubjectInfo("2024年4月 / 原创"), "2024-04")
        XCTAssertEqual(BgmP1ValueParser.extractEpisodeCountFromSubjectInfo("24话 / 2008年10月4日"), 24)

        let json = """
        {
          "id": 1014,
          "name": "とある魔術の禁書目録",
          "nameCN": "魔法禁书目录",
          "type": 2,
          "info": "24话 / 2008年10月4日 / 錦織博",
          "locked": false,
          "nsfw": false,
          "rating": {"rank": 3937, "count": [40,41,103], "score": 6.73, "total": 16294},
          "platform": {"id": 1, "type": "TV", "typeCN": "TV", "alias": "tv"},
          "images": {
            "large": "https://lain.bgm.tv/pic/cover/l/1014.jpg",
            "common": "https://lain.bgm.tv/r/400/pic/cover/l/1014.jpg",
            "medium": "https://lain.bgm.tv/r/200/pic/cover/l/1014.jpg",
            "small": "https://lain.bgm.tv/r/100/pic/cover/l/1014.jpg",
            "grid": "https://lain.bgm.tv/r/100x100/pic/cover/l/1014.jpg"
          }
        }
        """.data(using: .utf8)!

        let slim = try JSONDecoder().decode(BgmP1SearchSlimSubjectDTO.self, from: json)
        let searchDTO = slim.toBangumiSearchSubjectDTO()
        XCTAssertEqual(searchDTO.id, 1014)
        XCTAssertEqual(searchDTO.date, "2008-10-04")
        XCTAssertEqual(searchDTO.platform, "TV")
        XCTAssertEqual(searchDTO.totalEpisodes, 24)

        let rankingDTO = slim.toBgmSearchSubjectDTO()
        XCTAssertEqual(rankingDTO.id, 1014)
        XCTAssertEqual(rankingDTO.date, "2008-10-04")
        XCTAssertEqual(rankingDTO.score, 6.73, accuracy: 0.001)
        XCTAssertEqual(rankingDTO.rank, 3937)
        XCTAssertEqual(rankingDTO.totalEpisodes, 24)
    }

    func testMakeP1SearchAndRankingRequestPayloads() throws {
        let searchReq = BangumiRepository.makeP1SearchSubjectsRequest(
            keyword: "禁书",
            sort: .rank,
            types: [2],
            tags: ["科幻"],
            nsfw: false
        )
        let searchObj = try XCTUnwrap(
            JSONSerialization.jsonObject(with: JSONEncoder().encode(searchReq)) as? [String: Any]
        )
        XCTAssertEqual(searchObj["keyword"] as? String, "禁书")
        XCTAssertEqual(searchObj["sort"] as? String, "rank")
        let searchFilter = try XCTUnwrap(searchObj["filter"] as? [String: Any])
        XCTAssertEqual(searchFilter["tags"] as? [String], ["科幻"])
        XCTAssertEqual(searchFilter["rank"] as? [String], [">0"])
        XCTAssertEqual(searchFilter["nsfw"] as? Bool, false)

        let rankingReq = BangumiRepository.makeP1RankingSubjectsPayload(
            sort: "rank",
            metaTags: ["TV", "日本"]
        )
        let rankingObj = try XCTUnwrap(
            JSONSerialization.jsonObject(with: JSONEncoder().encode(rankingReq)) as? [String: Any]
        )
        let rankingFilter = try XCTUnwrap(rankingObj["filter"] as? [String: Any])
        XCTAssertEqual(rankingFilter["metaTags"] as? [String], ["TV", "日本"])
        XCTAssertEqual(rankingFilter["rank"] as? [String], [">0"])
    }

    func testSearchSubjectsLimitClampedTo20() {
        XCTAssertEqual(BangumiRepository.clampedSearchSubjectsLimit(-5), 1)
        XCTAssertEqual(BangumiRepository.clampedSearchSubjectsLimit(0), 1)
        XCTAssertEqual(BangumiRepository.clampedSearchSubjectsLimit(12), 12)
        XCTAssertEqual(BangumiRepository.clampedSearchSubjectsLimit(20), 20)
        XCTAssertEqual(BangumiRepository.clampedSearchSubjectsLimit(21), 20)
        XCTAssertEqual(BangumiRepository.clampedSearchSubjectsLimit(100), 20)
    }

    func testRelatedSubjectsType2QueryAndPaginationTriggers() {
        let type2Items = BangumiRepository.makeRelatedSubjectsQueryItems(type: 2, limit: 20, offset: 40)
        XCTAssertEqual(type2Items, [
            URLQueryItem(name: "type", value: "2"),
            URLQueryItem(name: "limit", value: "20"),
            URLQueryItem(name: "offset", value: "40")
        ])

        let untypedItems = BangumiRepository.makeRelatedSubjectsQueryItems(type: nil, limit: 150, offset: -3)
        XCTAssertEqual(untypedItems, [
            URLQueryItem(name: "limit", value: "100"),
            URLQueryItem(name: "offset", value: "0")
        ])

        let expandedPersons = [
            BgmRelatedPersonDTO(id: 100, name: "P1", relation: "原作", positionID: 1),
            BgmRelatedPersonDTO(id: 100, name: "P1", relation: "脚本", positionID: 2),
            BgmRelatedPersonDTO(id: 101, name: "P2", relation: "监督", positionID: 2)
        ]
        // Staff page result preserves rawCount (positions count) separately from expanded persons.count
        let staffPage = BgmSubjectStaffPageResult(persons: expandedPersons, rawCount: 2, total: 50)
        XCTAssertEqual(staffPage.rawCount, 2)
        XCTAssertEqual(staffPage.persons.count, 3)
        XCTAssertEqual(staffPage.total, 50)

        // Pagination trigger threshold
        XCTAssertFalse(AnimeDetailMetadataBuilder.shouldTriggerHorizontalPagination(
            currentIndex: 14, totalLoadedCount: 20, hasMore: true, isLoadingMore: false, prefetchThreshold: 5
        ))
        XCTAssertTrue(AnimeDetailMetadataBuilder.shouldTriggerHorizontalPagination(
            currentIndex: 15, totalLoadedCount: 20, hasMore: true, isLoadingMore: false, prefetchThreshold: 5
        ))
        XCTAssertFalse(AnimeDetailMetadataBuilder.shouldTriggerHorizontalPagination(
            currentIndex: 19, totalLoadedCount: 20, hasMore: false, isLoadingMore: false, prefetchThreshold: 5
        ))
        XCTAssertFalse(AnimeDetailMetadataBuilder.shouldTriggerHorizontalPagination(
            currentIndex: 19, totalLoadedCount: 20, hasMore: true, isLoadingMore: true, prefetchThreshold: 5
        ))
        XCTAssertFalse(AnimeDetailMetadataBuilder.shouldTriggerHorizontalPagination(
            currentIndex: 0, totalLoadedCount: 0, hasMore: true, isLoadingMore: false, prefetchThreshold: 5
        ))
    }

    func testOrderedRelatedSubjectsBatchPagination() async throws {
        XCTAssertEqual(BgmRelatedSubjectsCursor.defaultTypeOrder, [2, 1, 3, 4, 6])

        func makeItems(type: Int, count: Int, startID: Int) -> [BgmRelatedSubjectDTO] {
            (0..<count).map { idx in
                BgmRelatedSubjectDTO(id: startID + idx, type: type, name: "T\(type)-\(idx)")
            }
        }

        let dataset: [Int: [BgmRelatedSubjectDTO]] = [
            2: makeItems(type: 2, count: 22, startID: 2000),
            1: makeItems(type: 1, count: 3, startID: 1000),
            3: [],
            4: makeItems(type: 4, count: 16, startID: 4000),
            6: makeItems(type: 6, count: 2, startID: 6000)
        ]

        struct RecordedCall: Equatable {
            let type: Int
            let limit: Int
            let offset: Int
        }

        var calls: [RecordedCall] = []
        let fetchPage: (Int, Int, Int) async throws -> BgmPagedResponse<BgmRelatedSubjectDTO> = { type, limit, offset in
            calls.append(RecordedCall(type: type, limit: limit, offset: offset))
            let list = dataset[type] ?? []
            let slice = Array(list.dropFirst(offset).prefix(limit))
            return BgmPagedResponse(data: slice, total: list.count)
        }

        // Batch 1: fills all 20 from type 2
        let batch1 = try await BangumiRepository.fetchRelatedSubjectsBatch(
            cursor: BgmRelatedSubjectsCursor(),
            pageSize: 20,
            fetchPage: fetchPage
        )
        XCTAssertEqual(batch1.items.count, 20)
        XCTAssertEqual(batch1.items.map(\.type), Array(repeating: 2, count: 20))
        XCTAssertEqual(batch1.nextCursor, BgmRelatedSubjectsCursor(typeIndex: 0, offset: 20))
        XCTAssertTrue(batch1.nextCursor.hasMore)
        XCTAssertEqual(calls, [RecordedCall(type: 2, limit: 20, offset: 0)])

        // Batch 2: remaining 2 from type 2 -> 3 from type 1 -> 0 from type 3 -> 15 from type 4
        calls.removeAll()
        let batch2 = try await BangumiRepository.fetchRelatedSubjectsBatch(
            cursor: batch1.nextCursor,
            pageSize: 20,
            fetchPage: fetchPage
        )
        XCTAssertEqual(batch2.items.count, 20)
        XCTAssertEqual(
            batch2.items.map(\.type),
            Array(repeating: 2, count: 2) + Array(repeating: 1, count: 3) + Array(repeating: 4, count: 15)
        )
        XCTAssertEqual(batch2.nextCursor, BgmRelatedSubjectsCursor(typeIndex: 3, offset: 15))
        XCTAssertTrue(batch2.nextCursor.hasMore)
        XCTAssertEqual(calls, [
            RecordedCall(type: 2, limit: 20, offset: 20),
            RecordedCall(type: 1, limit: 18, offset: 0),
            RecordedCall(type: 3, limit: 15, offset: 0),
            RecordedCall(type: 4, limit: 15, offset: 0)
        ])

        // Batch 3: remaining 1 from type 4 -> 2 from type 6 -> done
        calls.removeAll()
        let batch3 = try await BangumiRepository.fetchRelatedSubjectsBatch(
            cursor: batch2.nextCursor,
            pageSize: 20,
            fetchPage: fetchPage
        )
        XCTAssertEqual(batch3.items.count, 3)
        XCTAssertEqual(batch3.items.map(\.type), [4, 6, 6])
        XCTAssertFalse(batch3.nextCursor.hasMore)
        XCTAssertEqual(calls, [
            RecordedCall(type: 4, limit: 20, offset: 15),
            RecordedCall(type: 6, limit: 19, offset: 0)
        ])

        // Partial failure mid-batch keeps collected items and pauses cursor on failed type
        struct StubError: Error {}
        let partial = try await BangumiRepository.fetchRelatedSubjectsBatch(
            cursor: BgmRelatedSubjectsCursor(),
            pageSize: 20
        ) { type, _, _ in
            if type == 2 {
                return BgmPagedResponse(data: makeItems(type: 2, count: 4, startID: 1), total: 4)
            }
            throw StubError()
        }
        XCTAssertEqual(partial.items.count, 4)
        XCTAssertEqual(partial.nextCursor, BgmRelatedSubjectsCursor(typeIndex: 1, offset: 0))
        XCTAssertTrue(partial.nextCursor.hasMore)

        // Initial failure before any item collected rethrows
        do {
            _ = try await BangumiRepository.fetchRelatedSubjectsBatch(
                cursor: BgmRelatedSubjectsCursor(),
                pageSize: 20
            ) { _, _, _ in
                throw StubError()
            }
            XCTFail("Expected initial fetch failure to rethrow")
        } catch is StubError {
            // Expected
        }
    }

    func testShouldUpdateEpisodeCollectionPreCheck() throws {
        XCTAssertTrue(BangumiRepository.shouldUpdateEpisodeCollection(currentStatus: nil, targetType: 2))
        XCTAssertTrue(BangumiRepository.shouldUpdateEpisodeCollection(currentStatus: 0, targetType: 2))
        XCTAssertFalse(BangumiRepository.shouldUpdateEpisodeCollection(currentStatus: 2, targetType: 2))
        XCTAssertTrue(BangumiRepository.shouldUpdateEpisodeCollection(currentStatus: 2, targetType: 0))
        XCTAssertFalse(BangumiRepository.shouldUpdateEpisodeCollection(currentStatus: nil, targetType: 0))
        XCTAssertFalse(BangumiRepository.shouldUpdateEpisodeCollection(currentStatus: 0, targetType: 0))

        let watchedEpisodeJSON = """
        {
          "id": 48238,
          "subjectID": 7843,
          "sort": 1,
          "type": 0,
          "disc": 0,
          "name": "Episode 1",
          "nameCN": "第1集",
          "duration": "00:23:40",
          "airdate": "2010-10-08",
          "comment": 10,
          "desc": "",
          "collection": {"status": 2, "updatedAt": 1791712183}
        }
        """.data(using: .utf8)!
        let watchedEpisode = try JSONDecoder().decode(BgmP1EpisodeDTO.self, from: watchedEpisodeJSON)
        XCTAssertFalse(BangumiRepository.shouldUpdateEpisodeCollection(
            currentStatus: watchedEpisode.collection?.status,
            targetType: 2
        ))
        XCTAssertTrue(BangumiRepository.shouldUpdateEpisodeCollection(
            currentStatus: watchedEpisode.collection?.status,
            targetType: 0
        ))

        let unwatchedEpisodeJSON = """
        {
          "id": 48239,
          "subjectID": 7843,
          "sort": 2,
          "type": 0,
          "disc": 0,
          "name": "Episode 2",
          "nameCN": "",
          "duration": "24m",
          "airdate": "2010-10-15",
          "comment": 0,
          "desc": ""
        }
        """.data(using: .utf8)!
        let unwatchedEpisode = try JSONDecoder().decode(BgmP1EpisodeDTO.self, from: unwatchedEpisodeJSON)
        XCTAssertTrue(BangumiRepository.shouldUpdateEpisodeCollection(
            currentStatus: unwatchedEpisode.collection?.status,
            targetType: 2
        ))
        XCTAssertFalse(BangumiRepository.shouldUpdateEpisodeCollection(
            currentStatus: unwatchedEpisode.collection?.status,
            targetType: 0
        ))
    }

    func testFilterEpisodesPageType0Workaround() throws {
        // Case 1: mixed page containing type 0/1/2/3 at offset 0 (matches live p1/subjects/253/episodes?type=0)
        let mixedJSON = """
        {
          "data": [
            {"id": 1, "subjectID": 253, "sort": 1, "type": 0, "disc": 0, "name": "Ep1", "nameCN": "", "duration": "24m", "airdate": "", "comment": 0, "desc": ""},
            {"id": 2, "subjectID": 253, "sort": 2, "type": 0, "disc": 0, "name": "Ep2", "nameCN": "", "duration": "24m", "airdate": "", "comment": 0, "desc": ""},
            {"id": 3, "subjectID": 253, "sort": 18.5, "type": 1, "disc": 0, "name": "SP1", "nameCN": "", "duration": "24m", "airdate": "", "comment": 0, "desc": ""},
            {"id": 4, "subjectID": 253, "sort": 1, "type": 2, "disc": 0, "name": "OP1", "nameCN": "", "duration": "1m30s", "airdate": "", "comment": 0, "desc": ""},
            {"id": 5, "subjectID": 253, "sort": 1, "type": 3, "disc": 0, "name": "ED1", "nameCN": "", "duration": "1m30s", "airdate": "", "comment": 0, "desc": ""}
          ],
          "total": 5
        }
        """.data(using: .utf8)!
        let mixedResponse = try JSONDecoder().decode(BgmPagedResponse<BgmP1EpisodeDTO>.self, from: mixedJSON)
        let mixedPage = BangumiRepository.filterEpisodesPage(mixedResponse, type: 0, offset: 0)
        XCTAssertEqual(mixedPage.episodes.map(\.id), [1, 2])
        XCTAssertEqual(mixedPage.total, 2)
        XCTAssertEqual(mixedPage.rawCount, 5)

        // Case 2: full type 0 page keeps server total so pagination continues
        let fullMainJSON = """
        {
          "data": [
            {"id": 10, "subjectID": 1, "sort": 1, "type": 0, "disc": 0, "name": "Ep1", "nameCN": "", "duration": "", "airdate": "", "comment": 0, "desc": ""},
            {"id": 11, "subjectID": 1, "sort": 2, "type": 0, "disc": 0, "name": "Ep2", "nameCN": "", "duration": "", "airdate": "", "comment": 0, "desc": ""}
          ],
          "total": 100
        }
        """.data(using: .utf8)!
        let fullMainResponse = try JSONDecoder().decode(BgmPagedResponse<BgmP1EpisodeDTO>.self, from: fullMainJSON)
        let fullMainPage = BangumiRepository.filterEpisodesPage(fullMainResponse, type: 0, offset: 0)
        XCTAssertEqual(fullMainPage.episodes.map(\.id), [10, 11])
        XCTAssertEqual(fullMainPage.total, 100)
        XCTAssertEqual(fullMainPage.rawCount, 2)

        // Case 3: tail page at offset 100 with 1 main + 1 SP sets total = 101
        let tailJSON = """
        {
          "data": [
            {"id": 101, "subjectID": 1, "sort": 101, "type": 0, "disc": 0, "name": "Ep101", "nameCN": "", "duration": "", "airdate": "", "comment": 0, "desc": ""},
            {"id": 102, "subjectID": 1, "sort": 1, "type": 1, "disc": 0, "name": "SP1", "nameCN": "", "duration": "", "airdate": "", "comment": 0, "desc": ""}
          ],
          "total": 102
        }
        """.data(using: .utf8)!
        let tailResponse = try JSONDecoder().decode(BgmPagedResponse<BgmP1EpisodeDTO>.self, from: tailJSON)
        let tailPage = BangumiRepository.filterEpisodesPage(tailResponse, type: 0, offset: 100)
        XCTAssertEqual(tailPage.episodes.map(\.id), [101])
        XCTAssertEqual(tailPage.total, 101)
        XCTAssertEqual(tailPage.rawCount, 2)
    }

    func testP1EpisodesUseIndexPlusOneForEpWhilePreservingSort() throws {
        let season2JSON = """
        {
          "data": [
            {"id": 1001, "subjectID": 999, "sort": 13, "type": 0, "disc": 0, "name": "S2E1", "nameCN": "第1集", "duration": "24m", "airdate": "", "comment": 0, "desc": "", "collection": {"status": 2, "updatedAt": 1700000001}},
            {"id": 1002, "subjectID": 999, "sort": 14, "type": 0, "disc": 0, "name": "S2E2", "nameCN": "第2集", "duration": "24m", "airdate": "", "comment": 0, "desc": ""},
            {"id": 1003, "subjectID": 999, "sort": 15, "type": 0, "disc": 0, "name": "S2E3", "nameCN": "第3集", "duration": "24m", "airdate": "", "comment": 0, "desc": ""},
            {"id": 1004, "subjectID": 999, "sort": 13.5, "type": 1, "disc": 0, "name": "SP", "nameCN": "特别篇", "duration": "24m", "airdate": "", "comment": 0, "desc": ""}
          ],
          "total": 4
        }
        """.data(using: .utf8)!
        let season2Response = try JSONDecoder().decode(BgmPagedResponse<BgmP1EpisodeDTO>.self, from: season2JSON)
        let result = BangumiRepository.makeEpisodesWithCollections(from: season2Response, type: 0, offset: 0)

        XCTAssertEqual(result.total, 3)
        XCTAssertEqual(result.episodes.map(\.ep), [1, 2, 3])
        XCTAssertEqual(result.episodes.map(\.sort), [13, 14, 15])
        XCTAssertEqual(result.userEpisodeCollections.count, 1)
        XCTAssertEqual(result.userEpisodeCollections[0].episode.ep, 1)
        XCTAssertEqual(result.userEpisodeCollections[0].episode.sort, 13)

        let pagedJSON = """
        {
          "data": [
            {"id": 2001, "subjectID": 999, "sort": 33, "type": 0, "disc": 0, "name": "Ep21", "nameCN": "", "duration": "24m", "airdate": "", "comment": 0, "desc": ""},
            {"id": 2002, "subjectID": 999, "sort": 34, "type": 0, "disc": 0, "name": "Ep22", "nameCN": "", "duration": "24m", "airdate": "", "comment": 0, "desc": ""}
          ],
          "total": 24
        }
        """.data(using: .utf8)!
        let pagedResponse = try JSONDecoder().decode(BgmPagedResponse<BgmP1EpisodeDTO>.self, from: pagedJSON)
        let pagedResult = BangumiRepository.makeEpisodesWithCollections(from: pagedResponse, type: 0, offset: 20)

        XCTAssertEqual(pagedResult.episodes.map(\.ep), [21, 22])
        XCTAssertEqual(pagedResult.episodes.map(\.sort), [33, 34])
    }
}
