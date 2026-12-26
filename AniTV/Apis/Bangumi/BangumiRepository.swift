//
//  BangumiRepository.swift
//  AniTV
//
//  Created by Feiran Yang on 2026/2/11.
//

import Foundation
import SQLiteData

// 定义一个专门的 Repository 来管理 Bangumi 的数据获取
struct BangumiRepository {
    private struct CurrentBangumiCredentials {
        let userID: Int
        let accessToken: String
    }

    private struct BatchEpisodeCollectionUpdateRequest: Encodable {
        let episodeID: [Int]
        let type: Int

        enum CodingKeys: String, CodingKey {
            case episodeID = "episode_id"
            case type
        }
    }

    private struct UserSubjectCollectionModifyPayload: Encodable {
        let type: Int?
    }

    private struct UserEpisodeCollectionModifyPayload: Encodable {
        let type: Int
    }

    private enum EpisodeCollectionType {
        static let none = 0
        static let watched = 2
    }

    private let client = NetworkClient.shared
    @Dependency(\.defaultDatabase) private var database
    
    /// 获取热门条目
    func fetchTrendingSubjects(
        type: Int = 2, // 2 = 动画
        limit: Int = 12,
        offset: Int = 0
    ) async throws -> BgmPagedResponse<TrendingSubjectDTO> {
        try await fetchPrivateTrendingSubjects(type: type, limit: limit, offset: offset)
    }

    /// 获取 next.bgm.tv 的热门条目，保留作为备用实现
    func fetchPrivateTrendingSubjects(
        type: Int = 2,
        limit: Int = 12,
        offset: Int = 0
    ) async throws -> BgmPagedResponse<TrendingSubjectDTO> {
        let queryItems = [
            URLQueryItem(name: "type", value: String(type)),
            URLQueryItem(name: "limit", value: String(limit)),
            URLQueryItem(name: "offset", value: String(offset))
        ]

        return try await client.request(
            url: BangumiAPI.priv.build("p1/trending/subjects"),
            queryItems: queryItems
        )
    }

    func fetchUserCollections(
        userID: Int? = nil,
        subjectType: Int = 2,
        collectionType: SubjectCollectionType = .watching,
        limit: Int = 24,
        offset: Int = 0
    ) async throws -> UserCollectionsResponseDTO {
        let credentials = try await currentBangumiCredentials()
        let resolvedUserID = try userIDPathComponent(userID ?? credentials.userID)

        var components = URLComponents(
            url: BangumiAPI.pub
                .build("v0/users")
                .appendingPathComponent(resolvedUserID)
                .appendingPathComponent("collections"),
            resolvingAgainstBaseURL: true
        )
        components?.queryItems = [
            URLQueryItem(name: "subject_type", value: String(subjectType)),
            URLQueryItem(name: "type", value: String(collectionType.rawValue)),
            URLQueryItem(name: "limit", value: String(limit)),
            URLQueryItem(name: "offset", value: String(offset))
        ]

        guard let url = components?.url else {
            throw NetworkError.invalidURL
        }

        return try await client.request(
            UserCollectionsResponseDTO.self,
            method: "GET",
            url: url,
            headers: authHeaders(accessToken: credentials.accessToken)
        )
    }
    
    func getEpisodes(
        type: Int = 0,
        limit: Int = 100,
        offset: Int = 0,
        id: Int
    ) async throws -> BgmPagedResponse<BgmEpisodeInfo> {
        let queryItems = [
            URLQueryItem(name: "type", value: String(type)),
            URLQueryItem(name: "limit", value: String(limit)),
            URLQueryItem(name: "offset", value: String(offset)),
            URLQueryItem(name: "subject_id", value: String(id))
        ]
        
        return try await client.request(
            BgmPagedResponse<BgmEpisodeInfo>.self,
            method: "GET",
            url: BangumiAPI.pub.build("v0/episodes"),
            queryItems: queryItems,
            headers: await optionalAuthHeaders()
        )
    }

    func fetchUserEpisodeCollections(
        subjectID: Int,
        userID: Int? = nil
    ) async throws -> [BgmUserEpisodeCollectionDTO] {
        let credentials = try await currentBangumiCredentials()

        let url = BangumiAPI.pub
            .build("v0/users")
            .appendingPathComponent("-")
            .appendingPathComponent("collections")
            .appendingPathComponent(String(subjectID))
            .appendingPathComponent("episodes")

        let pageSize = 1000
        var offset = 0
        var collections: [BgmUserEpisodeCollectionDTO] = []
        var total = Int.max

        repeat {
            let response = try await client.request(
                BgmPagedResponse<BgmUserEpisodeCollectionDTO>.self,
                method: "GET",
                url: url,
                queryItems: [
                    URLQueryItem(name: "limit", value: String(pageSize)),
                    URLQueryItem(name: "offset", value: String(offset))
                ],
                headers: authHeaders(accessToken: credentials.accessToken)
            )
            collections.append(contentsOf: response.data)
            total = response.total
            offset += response.data.count

            guard !response.data.isEmpty else { break }
        } while collections.count < total

        return collections
    }

    private func fetchAllEpisodes(subjectID: Int) async throws -> [BgmEpisodeInfo] {
        let pageSize = 1000
        var offset = 0
        var episodes: [BgmEpisodeInfo] = []
        var total = Int.max

        repeat {
            let response = try await getEpisodes(limit: pageSize, offset: offset, id: subjectID)
            episodes.append(contentsOf: response.data)
            total = response.total
            offset += response.data.count

            guard !response.data.isEmpty else { break }
        } while episodes.count < total

        return episodes
    }

    private func markSubjectCollectedIfAllEpisodesWatched(
        subjectID: Int,
        userID: Int? = nil
    ) async throws {
        let episodes = try await fetchAllEpisodes(subjectID: subjectID)
        let episodeIDs = Set(episodes.map(\.id))
        guard !episodeIDs.isEmpty else { return }

        let remoteCollections = try await fetchUserEpisodeCollections(subjectID: subjectID, userID: userID)
        let watchedEpisodeIDs = Set(
            remoteCollections
                .filter { $0.type == EpisodeCollectionType.watched }
                .map { $0.episode.id }
        )

        guard episodeIDs.isSubset(of: watchedEpisodeIDs) else { return }

        try await setSubjectCollectionType(
            subjectID: subjectID,
            type: SubjectCollectionType.collected.rawValue,
            userID: userID
        )
    }

    func currentUserCollection(
        subjectID: Int,
        userID: Int? = nil
    ) async throws -> UserSubjectCollectionDTO? {
        let credentials = try await currentBangumiCredentials()
        let resolvedUserID = try userIDPathComponent(userID ?? credentials.userID)
        let url = BangumiAPI.pub
            .build("v0/users")
            .appendingPathComponent(resolvedUserID)
            .appendingPathComponent("collections")
            .appendingPathComponent(String(subjectID))

        let response = try await client.requestResponse(
            method: "GET",
            url: url,
            headers: authHeaders(accessToken: credentials.accessToken),
            acceptableStatusCodes: Set(NetworkClient.successStatusCodes).union([404])
        )
        guard response.response.statusCode != 404 else { return nil }

        return try JSONDecoder().decode(UserSubjectCollectionDTO.self, from: response.data)
    }

    func ensureSubjectCollectionWatchingIfNeeded(
        subjectID: Int,
        userID: Int? = nil
    ) async throws {
        let credentials = try await currentBangumiCredentials()
        let resolvedUserID = try userIDPathComponent(userID ?? credentials.userID)
        let currentCollection = try await currentUserCollection(
            subjectID: subjectID,
            userID: userID
        )
        guard currentCollection == nil else { return }

        let url = BangumiAPI.pub
            .build("v0/users")
            .appendingPathComponent(resolvedUserID)
            .appendingPathComponent("collections")
            .appendingPathComponent(String(subjectID))

        try await client.requestVoid(
            method: "POST",
            url: url,
            headers: jsonAuthHeaders(accessToken: credentials.accessToken),
            body: try JSONEncoder().encode(
                UserSubjectCollectionModifyPayload(type: SubjectCollectionType.watching.rawValue)
            )
        )
    }

    func setSubjectCollectionType(
        subjectID: Int,
        type: Int,
        userID: Int? = nil
    ) async throws {
        let credentials = try await currentBangumiCredentials()
        let url = BangumiAPI.pub
            .build("v0/users")
            .appendingPathComponent("-")
            .appendingPathComponent("collections")
            .appendingPathComponent(String(subjectID))

        let currentCollection = try await currentUserCollection(
            subjectID: subjectID,
            userID: userID
        )
        let body = try JSONEncoder().encode(UserSubjectCollectionModifyPayload(type: type))
        if currentCollection == nil {
            try await client.requestVoid(
                method: "POST",
                url: url,
                headers: jsonAuthHeaders(accessToken: credentials.accessToken),
                body: body
            )
        } else {
            try await client.requestVoid(
                method: "PATCH",
                url: url,
                headers: jsonAuthHeaders(accessToken: credentials.accessToken),
                body: body
            )
        }
    }

    func markEpisodesWatched(
        subjectID: Int,
        episodeIDs: [Int],
        userID: Int? = nil
    ) async throws {
        let uniqueEpisodeIDs = Array(Set(episodeIDs)).sorted()
        guard !uniqueEpisodeIDs.isEmpty else { return }

        let remoteCollections = try await fetchUserEpisodeCollections(subjectID: subjectID, userID: userID)
        let watchedEpisodeIDs = Set(
            remoteCollections
                .filter { $0.type == EpisodeCollectionType.watched }
                .map { $0.episode.id }
        )
        let episodeIDsToMarkWatched = uniqueEpisodeIDs.filter { !watchedEpisodeIDs.contains($0) }

        if !episodeIDsToMarkWatched.isEmpty {
            let credentials = try await currentBangumiCredentials()
            let url = BangumiAPI.pub
                .build("v0/users")
                .appendingPathComponent("-")
                .appendingPathComponent("collections")
                .appendingPathComponent(String(subjectID))
                .appendingPathComponent("episodes")

            try await client.requestVoid(
                method: "PATCH",
                url: url,
                headers: jsonAuthHeaders(accessToken: credentials.accessToken),
                body: try JSONEncoder().encode(
                    BatchEpisodeCollectionUpdateRequest(
                        episodeID: episodeIDsToMarkWatched,
                        type: EpisodeCollectionType.watched
                    )
                )
            )
        }

        try await markSubjectCollectedIfAllEpisodesWatched(subjectID: subjectID, userID: userID)
    }

    func setEpisodeCollectionType(
        episodeID: Int,
        type: Int,
        userID: Int? = nil
    ) async throws {
        let credentials = try await currentBangumiCredentials()
        let url = BangumiAPI.pub
            .build("v0/users")
            .appendingPathComponent("-")
            .appendingPathComponent("collections")
            .appendingPathComponent("-")
            .appendingPathComponent("episodes")
            .appendingPathComponent(String(episodeID))

        try await client.requestVoid(
            method: "PUT",
            url: url,
            headers: jsonAuthHeaders(accessToken: credentials.accessToken),
            body: try JSONEncoder().encode(
                UserEpisodeCollectionModifyPayload(type: type)
            )
        )
    }

    /// 获取条目详情
    /// GET /v0/subjects/{subjectID}
    func getSubject(subjectID: Int) async throws -> SubjectDetailDTO {
        try await client.request(
            SubjectDetailDTO.self,
            method: "GET",
            url: BangumiAPI.pub.build("v0/subjects/\(subjectID)"),
            headers: await optionalAuthHeaders()
        )
    }

    struct RankingFilterPayload: Encodable, Sendable {
        let type: [Int]
        let metaTags: [String]?
        let airDate: [String]?
        let rank: [String]?
        let nsfw: Bool

        enum CodingKeys: String, CodingKey {
            case type
            case metaTags = "meta_tags"
            case airDate = "air_date"
            case rank
            case nsfw
        }

        nonisolated func encode(to encoder: Encoder) throws {
            var container = encoder.container(keyedBy: CodingKeys.self)
            try container.encode(type, forKey: .type)
            try container.encodeIfPresent(metaTags, forKey: .metaTags)
            try container.encodeIfPresent(airDate, forKey: .airDate)
            try container.encodeIfPresent(rank, forKey: .rank)
            try container.encode(nsfw, forKey: .nsfw)
        }
    }

    struct RankingRequestPayload: Encodable, Sendable {
        let keyword: String
        let sort: String
        let filter: RankingFilterPayload

        enum CodingKeys: String, CodingKey {
            case keyword
            case sort
            case filter
        }

        nonisolated func encode(to encoder: Encoder) throws {
            var container = encoder.container(keyedBy: CodingKeys.self)
            try container.encode(keyword, forKey: .keyword)
            try container.encode(sort, forKey: .sort)
            try container.encode(filter, forKey: .filter)
        }
    }

    nonisolated static func makeSearchSubjectsRequest(
        keyword: String,
        sort: BangumiSearchSort = .match,
        types: [Int] = [2],
        tags: [String]? = nil,
        airDates: [String]? = nil,
        nsfw: Bool? = false
    ) -> BangumiSearchSubjectsRequest {
        let resolvedTags = (tags?.isEmpty == false) ? tags : nil
        let resolvedAirDates = (airDates?.isEmpty == false) ? airDates : nil
        // Bangumi indexes unranked subjects as rank = 0; exclude them when sorting by rank ascending.
        let resolvedRank = sort == .rank ? [">0"] : nil
        return BangumiSearchSubjectsRequest(
            keyword: keyword,
            sort: sort,
            filter: BangumiSearchSubjectsFilter(
                type: types.isEmpty ? nil : types,
                tag: resolvedTags,
                airDate: resolvedAirDates,
                rank: resolvedRank,
                nsfw: nsfw
            )
        )
    }

    nonisolated static func makeRankingSubjectsPayload(
        sort: String = "rank",
        metaTags: [String] = [],
        airDateConditions: [String] = []
    ) -> RankingRequestPayload {
        let cleanMetaTags = metaTags
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        let cleanAirDates = airDateConditions
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        let resolvedRank = sort == "rank" ? [">0"] : nil

        return RankingRequestPayload(
            keyword: "",
            sort: sort,
            filter: RankingFilterPayload(
                type: [2],
                metaTags: cleanMetaTags.isEmpty ? nil : cleanMetaTags,
                airDate: cleanAirDates.isEmpty ? nil : cleanAirDates,
                rank: resolvedRank,
                nsfw: false
            )
        )
    }

    /// 搜索条目
    /// POST /v0/search/subjects
    func searchSubjects(
        keyword: String,
        sort: BangumiSearchSort = .match,
        types: [Int] = [2],
        tags: [String]? = nil,
        airDates: [String]? = nil,
        nsfw: Bool? = false,
        limit: Int = 20,
        offset: Int = 0
    ) async throws -> BangumiSearchSubjectsResponseDTO {
        let resolvedLimit = max(1, min(limit, 20))
        let resolvedOffset = max(0, offset)
        let payload = Self.makeSearchSubjectsRequest(
            keyword: keyword,
            sort: sort,
            types: types,
            tags: tags,
            airDates: airDates,
            nsfw: nsfw
        )

        var headers = jsonHeaders()
        if nsfw != false, let credentials = try? await currentBangumiCredentials() {
            headers = jsonAuthHeaders(accessToken: credentials.accessToken)
        }

        return try await client.request(
            BangumiSearchSubjectsResponseDTO.self,
            method: "POST",
            url: BangumiAPI.pub.build("v0/search/subjects"),
            queryItems: [
                URLQueryItem(name: "limit", value: String(resolvedLimit)),
                URLQueryItem(name: "offset", value: String(resolvedOffset))
            ],
            headers: headers,
            body: try JSONEncoder().encode(payload)
        )
    }

    /// 动画排行榜 / 多维筛选
    /// POST /v0/search/subjects
    func fetchRankingSubjects(
        sort: String = "rank",
        metaTags: [String] = [],
        airDateConditions: [String] = [],
        limit: Int = 24,
        offset: Int = 0
    ) async throws -> BgmPagedResponse<BgmSearchSubjectDTO> {
        let payload = Self.makeRankingSubjectsPayload(
            sort: sort,
            metaTags: metaTags,
            airDateConditions: airDateConditions
        )

        return try await client.request(
            BgmPagedResponse<BgmSearchSubjectDTO>.self,
            method: "POST",
            url: BangumiAPI.pub.build("v0/search/subjects"),
            queryItems: [
                URLQueryItem(name: "limit", value: String(limit)),
                URLQueryItem(name: "offset", value: String(offset))
            ],
            headers: jsonHeaders(),
            body: try JSONEncoder().encode(payload)
        )
    }

    /// 获取条目关联条目
    /// GET /v0/subjects/{subjectID}/subjects
    func getRelatedSubjects(subjectID: Int) async throws -> [BgmRelatedSubjectDTO] {
        try await client.request(
            [BgmRelatedSubjectDTO].self,
            method: "GET",
            url: BangumiAPI.pub.build("v0/subjects/\(subjectID)/subjects"),
            headers: await optionalAuthHeaders()
        )
    }

    /// 获取条目角色与声优
    /// GET /v0/subjects/{subjectID}/characters
    func getSubjectCharacters(subjectID: Int) async throws -> [BgmRelatedCharacterDTO] {
        try await client.request(
            [BgmRelatedCharacterDTO].self,
            method: "GET",
            url: BangumiAPI.pub.build("v0/subjects/\(subjectID)/characters"),
            headers: await optionalAuthHeaders()
        )
    }

    /// 获取条目制作人员
    /// GET /v0/subjects/{subjectID}/persons
    func getSubjectPersons(subjectID: Int) async throws -> [BgmRelatedPersonDTO] {
        try await client.request(
            [BgmRelatedPersonDTO].self,
            method: "GET",
            url: BangumiAPI.pub.build("v0/subjects/\(subjectID)/persons"),
            headers: await optionalAuthHeaders()
        )
    }

    /// 获取条目吐槽箱评论
    /// GET https://next.bgm.tv/p1/subjects/{subjectID}/comments
    func getSubjectComments(
        subjectID: Int,
        limit: Int = 20,
        offset: Int = 0
    ) async throws -> BgmPagedResponse<BgmSubjectCommentDTO> {
        try await client.request(
            BgmPagedResponse<BgmSubjectCommentDTO>.self,
            method: "GET",
            url: BangumiAPI.priv.build("p1/subjects/\(subjectID)/comments"),
            queryItems: [
                URLQueryItem(name: "limit", value: String(limit)),
                URLQueryItem(name: "offset", value: String(offset))
            ]
        )
    }

    /// 获取角色详情
    /// GET https://next.bgm.tv/p1/characters/{characterID}
    func getCharacter(characterID: Int) async throws -> BgmCharacterDetailDTO {
        try await client.request(
            BgmCharacterDetailDTO.self,
            method: "GET",
            url: BangumiAPI.priv.build("p1/characters/\(characterID)"),
            headers: await optionalAuthHeaders()
        )
    }

    /// 获取角色出演作品
    /// GET https://next.bgm.tv/p1/characters/{characterID}/casts
    func getCharacterCasts(
        characterID: Int,
        subjectType: Int? = 2,
        type: Int? = nil,
        limit: Int = 100,
        offset: Int = 0
    ) async throws -> BgmPagedResponse<BgmCharacterSubjectDTO> {
        let resolvedLimit = max(1, min(limit, 100))
        let resolvedOffset = max(0, offset)
        var queryItems: [URLQueryItem] = [
            URLQueryItem(name: "limit", value: String(resolvedLimit)),
            URLQueryItem(name: "offset", value: String(resolvedOffset))
        ]
        if let subjectType {
            queryItems.append(URLQueryItem(name: "subjectType", value: String(subjectType)))
        }
        if let type {
            queryItems.append(URLQueryItem(name: "type", value: String(type)))
        }

        return try await client.request(
            BgmPagedResponse<BgmCharacterSubjectDTO>.self,
            method: "GET",
            url: BangumiAPI.priv.build("p1/characters/\(characterID)/casts"),
            queryItems: queryItems,
            headers: await optionalAuthHeaders()
        )
    }

    /// 分页拉取角色全部动画（subjectType = 2）出演记录
    func fetchAllCharacterAnimeCasts(
        characterID: Int,
        pageSize: Int = 100,
        maxPages: Int = 5
    ) async throws -> [BgmCharacterSubjectDTO] {
        let resolvedPageSize = max(1, min(pageSize, 100))
        var offset = 0
        var page = 0
        var collected: [BgmCharacterSubjectDTO] = []
        var total = Int.max

        while page < maxPages && collected.count < total {
            let response = try await getCharacterCasts(
                characterID: characterID,
                subjectType: 2,
                type: nil,
                limit: resolvedPageSize,
                offset: offset
            )
            page += 1
            total = response.total
            guard !response.data.isEmpty else { break }
            collected.append(contentsOf: response.data)
            offset += response.data.count
        }

        return collected
    }

    /// 获取角色关联角色
    /// GET https://next.bgm.tv/p1/characters/{characterID}/relations
    func getCharacterRelations(
        characterID: Int,
        limit: Int = 100,
        offset: Int = 0
    ) async throws -> BgmPagedResponse<BgmCharacterRelationDTO> {
        let resolvedLimit = max(1, min(limit, 100))
        let resolvedOffset = max(0, offset)
        return try await client.request(
            BgmPagedResponse<BgmCharacterRelationDTO>.self,
            method: "GET",
            url: BangumiAPI.priv.build("p1/characters/\(characterID)/relations"),
            queryItems: [
                URLQueryItem(name: "limit", value: String(resolvedLimit)),
                URLQueryItem(name: "offset", value: String(resolvedOffset))
            ],
            headers: await optionalAuthHeaders()
        )
    }

    /// 获取角色吐槽箱（p1 直接返回数组）
    /// GET https://next.bgm.tv/p1/characters/{characterID}/comments
    func getCharacterComments(characterID: Int) async throws -> [BgmCharacterCommentDTO] {
        try await client.request(
            [BgmCharacterCommentDTO].self,
            method: "GET",
            url: BangumiAPI.priv.build("p1/characters/\(characterID)/comments"),
            headers: await optionalAuthHeaders()
        )
    }

    func fetchLargeImages(subjectIDs: [Int]) async throws -> [Int: String] {
        guard !subjectIDs.isEmpty else { return [:] }

        let url = BangumiAPI.pub.build("v0/graphql")
        let decoded = try await client.request(
            BangumiGraphQLResponse<[String: BangumiGraphQLSubjectNode?]>.self,
            method: "POST",
            url: url,
            headers: jsonHeaders(),
            body: try JSONEncoder().encode(
                BangumiGraphQLRequest(query: makeSubjectImagesQuery(subjectIDs: subjectIDs))
            )
        )

        if let errors = decoded.errors, !errors.isEmpty, decoded.data == nil {
            throw ChiiError(message: errors.map(\.message).joined(separator: "\n"))
        }

        var imagesBySubjectID: [Int: String] = [:]
        if let data = decoded.data {
            for node in data.values {
                guard let node, !node.images.large.isEmpty else { continue }
                imagesBySubjectID[node.id] = node.images.large
            }
        }

        return imagesBySubjectID
    }

    func fetchTimelineSubjectDetails(subjectIDs: [Int]) async throws -> [Int: BangumiGraphQLTimelineSubjectNode] {
        let uniqueSubjectIDs = Array(Set(subjectIDs)).sorted()
        guard !uniqueSubjectIDs.isEmpty else { return [:] }

        var subjectsByID: [Int: BangumiGraphQLTimelineSubjectNode] = [:]
        for batch in uniqueSubjectIDs.chunked(into: 40) {
            let query = makeTimelineSubjectDetailsQuery(subjectIDs: batch)
            let variables = Dictionary(
                uniqueKeysWithValues: batch.enumerated().map { index, subjectID in
                    ("id\(index)", subjectID)
                }
            )

            let url = BangumiAPI.pub.build("v0/graphql")
            let decoded = try await client.request(
                BangumiGraphQLResponse<[String: BangumiGraphQLTimelineSubjectNode?]>.self,
                method: "POST",
                url: url,
                headers: jsonHeaders(),
                body: try JSONEncoder().encode(
                    BangumiGraphQLRequest(query: query, variables: variables)
                )
            )

            if let errors = decoded.errors, !errors.isEmpty, decoded.data == nil {
                throw ChiiError(message: errors.map { $0.message }.joined(separator: "\n"))
            }

            if let data = decoded.data {
                for node in data.values {
                    guard let node else { continue }
                    subjectsByID[node.id] = node
                }
            }
        }

        return subjectsByID
    }

    func fetchHeroSubjectDetails(subjectIDs: [Int]) async throws -> [Int: BangumiGraphQLHeroSubjectNode] {
        let uniqueSubjectIDs = Array(Set(subjectIDs)).sorted()
        guard !uniqueSubjectIDs.isEmpty else { return [:] }

        var subjectsByID: [Int: BangumiGraphQLHeroSubjectNode] = [:]
        for batch in uniqueSubjectIDs.chunked(into: 40) {
            let query = makeHeroSubjectDetailsQuery(subjectIDs: batch)
            let variables = Dictionary(
                uniqueKeysWithValues: batch.enumerated().map { index, subjectID in
                    ("id\(index)", subjectID)
                }
            )

            let url = BangumiAPI.pub.build("v0/graphql")
            let decoded = try await client.request(
                BangumiGraphQLResponse<[String: BangumiGraphQLHeroSubjectNode?]>.self,
                method: "POST",
                url: url,
                headers: jsonHeaders(),
                body: try JSONEncoder().encode(
                    BangumiGraphQLRequest(query: query, variables: variables)
                )
            )

            if let errors = decoded.errors, !errors.isEmpty, decoded.data == nil {
                throw ChiiError(message: errors.map { $0.message }.joined(separator: "\n"))
            }

            if let data = decoded.data {
                for node in data.values {
                    guard let node else { continue }
                    subjectsByID[node.id] = node
                }
            }
        }

        return subjectsByID
    }

    private func fetchBrowserTrendingSubjects(
        type: Int,
        limit: Int,
        offset: Int
    ) async throws -> BgmPagedResponse<TrendingSubjectDTO> {
        let pageSize = 24
        let page = max(offset / pageSize + 1, 1)
        let localOffset = max(offset % pageSize, 0)
        let mediaPath = try browserMediaPath(for: type)

        var components = URLComponents(url: BangumiAPI.web.build("\(mediaPath)/browser/"), resolvingAgainstBaseURL: true)
        components?.queryItems = [
            URLQueryItem(name: "sort", value: "trends"),
            URLQueryItem(name: "page", value: String(page))
        ]

        guard let url = components?.url else {
            throw NetworkError.invalidURL
        }

        let data = try await client.get(
            url: url,
            headers: ["Accept": "text/html,application/xhtml+xml"]
        )

        guard let html = String(data: data, encoding: .utf8) else {
            throw ChiiError(message: "Failed to decode Bangumi browser HTML as UTF-8")
        }

        let parsed = try BangumiBrowserTrendingParser.parse(html: html, subjectType: type)
        let sliced = Array(parsed.data.dropFirst(localOffset).prefix(limit))
        return BgmPagedResponse(data: sliced, total: parsed.total)
    }

    private func browserMediaPath(for type: Int) throws -> String {
        switch type {
        case 1:
            return "book"
        case 2:
            return "anime"
        case 3:
            return "music"
        case 4:
            return "game"
        case 6:
            return "real"
        default:
            throw ChiiError(message: "Unsupported Bangumi browser subject type: \(type)")
        }
    }

    private func makeSubjectImagesQuery(subjectIDs: [Int]) -> String {
        let subjectSelections = subjectIDs.map { subjectID in
            "subject_\(subjectID): subject(id: \(subjectID)) { ...SubjectFragment }"
        }
        .joined(separator: "\n")

        return """
        fragment SubjectFragment on Subject {
          id
          images { large }
        }

        query TrendingSubjectImages {
        \(subjectSelections)
        }
        """
    }

    private func makeTimelineSubjectDetailsQuery(subjectIDs: [Int]) -> String {
        let variableDefinitions = subjectIDs.enumerated().map { index, _ in
            "$id\(index): Int!"
        }
        .joined(separator: ", ")

        let subjectSelections = subjectIDs.enumerated().map { index, _ in
            "s\(index): subject(id: $id\(index)) { ...SubjectFragment }"
        }
        .joined(separator: "\n")

        return """
        fragment Ep on Episode {
          id
          airdate
          name
          name_cn
          sort
        }

        fragment SubjectFragment on Subject {
          id
          images {
            common
            grid
            large
            medium
            small
          }
          name
          name_cn
          episodes: episodes(limit: 100) { ...Ep }
        }

        query TimelineSubjectDetails(\(variableDefinitions)) {
        \(subjectSelections)
        }
        """
    }

    private func makeHeroSubjectDetailsQuery(subjectIDs: [Int]) -> String {
        let variableDefinitions = subjectIDs.enumerated().map { index, _ in
            "$id\(index): Int!"
        }
        .joined(separator: ", ")

        let subjectSelections = subjectIDs.enumerated().map { index, _ in
            "s\(index): subject(id: $id\(index)) { ...HeroSubjectFragment }"
        }
        .joined(separator: "\n")

        return """
        fragment HeroEpisodeFragment on Episode {
          id
          airdate
          description
          name
          name_cn
          sort
          type
        }

        fragment HeroSubjectFragment on Subject {
          id
          name
          name_cn
          summary
          episodes: episodes(limit: 50, offset: 0, type: 0) { ...HeroEpisodeFragment }
        }

        query HeroSubjectDetails(\(variableDefinitions)) {
        \(subjectSelections)
        }
        """
    }

    internal func optionalAuthHeaders() async -> [String: String] {
        guard let credentials = try? await currentBangumiCredentials() else {
            return [:]
        }
        return authHeaders(accessToken: credentials.accessToken)
    }

    private func authHeaders(accessToken: String) -> [String: String] {
        ["Authorization": "Bearer \(accessToken)"]
    }

    private func jsonHeaders() -> [String: String] {
        ["Content-Type": "application/json"]
    }

    private func jsonAuthHeaders(accessToken: String) -> [String: String] {
        authHeaders(accessToken: accessToken).merging(jsonHeaders()) { _, new in new }
    }

    private func currentBangumiCredentials() async throws -> CurrentBangumiCredentials {
        guard let profile = try await AniTVDatabase.currentUserProfile(in: database),
              profile.isAuthenticated,
              let userID = profile.effectiveBgmUserID,
              let accessToken = profile.accessToken?.trimmingCharacters(in: .whitespacesAndNewlines),
              !accessToken.isEmpty else {
            throw ChiiError.requireLogin
        }

        return CurrentBangumiCredentials(userID: userID, accessToken: accessToken)
    }

    private func userIDPathComponent(_ userID: Int) throws -> String {
        guard userID > 0 else { throw NetworkError.invalidURL }
        return String(userID)
    }

}

private extension Array {
    func chunked(into size: Int) -> [[Element]] {
        guard size > 0, !isEmpty else { return isEmpty ? [] : [self] }

        var result: [[Element]] = []
        result.reserveCapacity((count + size - 1) / size)

        var index = startIndex
        while index < endIndex {
            let end = self.index(index, offsetBy: size, limitedBy: endIndex) ?? endIndex
            result.append(Array(self[index..<end]))
            index = end
        }

        return result
    }
}
