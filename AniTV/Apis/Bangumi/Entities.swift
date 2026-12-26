//
//  Entities.swift
//  AniTV
//
//  Created by Feiran Yang on 2026/2/11.
//

import Foundation

// MARK: - Root Response
struct BgmPagedResponse<T: Codable & Sendable>: Codable, Sendable {
    let data: [T]
    let total: Int
    
    enum CodingKeys: String, CodingKey {
        case data, total
    }
    
    nonisolated init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.data = try container.decode([T].self, forKey: .data)
        self.total = try container.decode(Int.self, forKey: .total)
    }
    
    nonisolated func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(data, forKey: .data)
        try container.encode(total, forKey: .total)
    }

    init(data: [T], total: Int) {
        self.data = data
        self.total = total
    }
}

// MARK: - Trending Item
struct TrendingSubjectDTO: Codable, Identifiable, Sendable {
    let count: Int
    let subject: SlimSubjectDTO
    
    var id: Int { subject.id }
    
    enum CodingKeys: String, CodingKey {
        case count, subject
    }
    
    // 🔥 强制修复：手动实现 nonisolated 初始化
    // 这行代码告诉编译器：此初始化方法可以在后台线程安全运行
    nonisolated init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.count = try container.decode(Int.self, forKey: .count)
        self.subject = try container.decode(SlimSubjectDTO.self, forKey: .subject)
    }
    
    // 对应的 Encode 方法（为了满足 Codable）
    nonisolated func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(count, forKey: .count)
        try container.encode(subject, forKey: .subject)
    }

    init(count: Int, subject: SlimSubjectDTO) {
        self.count = count
        self.subject = subject
    }
}

// MARK: - Subject Info
struct SlimSubjectDTO: Codable, Identifiable, Sendable {
    let id: Int
    let name: String
    let nameCN: String
    let type: Int
    let info: String
    let locked: Bool
    let nsfw: Bool
    let rating: SubjectRating
    let images: SubjectImages
    
    enum CodingKeys: String, CodingKey {
        case id, name, nameCN, type, info, locked, nsfw, rating, images
    }
    
    // 🔥 强制修复：手动实现 nonisolated 初始化
    // 如果 DTO 嵌套层级深，底层的这个 nonisolated 至关重要
    nonisolated init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decode(Int.self, forKey: .id)
        self.name = try container.decode(String.self, forKey: .name)
        // 注意：如果 JSON 可能缺省 nameCN，这里可以用 decodeIfPresent，或者给默认值
        self.nameCN = try container.decode(String.self, forKey: .nameCN)
        self.type = try container.decode(Int.self, forKey: .type)
        self.info = try container.decode(String.self, forKey: .info)
        self.locked = try container.decode(Bool.self, forKey: .locked)
        self.nsfw = try container.decode(Bool.self, forKey: .nsfw)
        self.rating = try container.decode(SubjectRating.self, forKey: .rating)
        self.images = try container.decode(SubjectImages.self, forKey: .images)
    }
    
    nonisolated func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(name, forKey: .name)
        try container.encode(nameCN, forKey: .nameCN)
        try container.encode(type, forKey: .type)
        try container.encode(info, forKey: .info)
        try container.encode(locked, forKey: .locked)
        try container.encode(nsfw, forKey: .nsfw)
        try container.encode(rating, forKey: .rating)
        try container.encode(images, forKey: .images)
    }

    init(
        id: Int,
        name: String,
        nameCN: String,
        type: Int,
        info: String,
        locked: Bool,
        nsfw: Bool,
        rating: SubjectRating,
        images: SubjectImages
    ) {
        self.id = id
        self.name = name
        self.nameCN = nameCN
        self.type = type
        self.info = info
        self.locked = locked
        self.nsfw = nsfw
        self.rating = rating
        self.images = images
    }
}

// MARK: - Rating
struct SubjectRating: Codable, Sendable {
    let rank: Int
    let count: [String: Int]?
    let score: Double
    let total: Int

    enum CodingKeys: String, CodingKey {
        case rank, count, score, total
    }

    nonisolated init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.rank = (try? container.decode(Int.self, forKey: .rank)) ?? 0
        self.score = (try? container.decode(Double.self, forKey: .score)) ?? 0
        self.total = (try? container.decode(Int.self, forKey: .total)) ?? 0

        if let dict = try? container.decode([String: Int].self, forKey: .count) {
            self.count = dict
        } else if let arr = try? container.decode([Int].self, forKey: .count) {
            self.count = Dictionary(uniqueKeysWithValues: arr.enumerated().map { (String($0.offset + 1), $0.element) })
        } else {
            self.count = nil
        }
    }

    nonisolated func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(rank, forKey: .rank)
        try container.encodeIfPresent(count, forKey: .count)
        try container.encode(score, forKey: .score)
        try container.encode(total, forKey: .total)
    }

    nonisolated init(rank: Int, count: [String: Int]? = nil, score: Double, total: Int) {
        self.rank = rank
        self.count = count
        self.score = score
        self.total = total
    }
}

// MARK: - Images
struct SubjectImages: Codable, Sendable {
    let large: String
    let common: String
    let medium: String
    let small: String
    let grid: String
}

enum SubjectCollectionType: Int, Codable, Sendable {
    case wish = 1
    case collected = 2
    case watching = 3
    case onHold = 4
    case dropped = 5
}

struct UserCollectionsResponseDTO: Codable, Sendable {
    let data: [UserSubjectCollectionDTO]
    let total: Int?
    let limit: Int?
    let offset: Int?

    init(data: [UserSubjectCollectionDTO], total: Int? = nil, limit: Int? = nil, offset: Int? = nil) {
        self.data = data
        self.total = total
        self.limit = limit
        self.offset = offset
    }
}

struct UserSubjectCollectionDTO: Codable, Identifiable, Sendable {
    let subjectID: Int
    let subjectType: Int
    let rate: Int
    let type: Int
    let comment: String?
    let tags: [String]
    let epStatus: Int
    let volStatus: Int
    let updatedAt: String
    let isPrivate: Bool
    let subject: BgmCollectionSubjectDTO?

    var id: Int { subjectID }

    enum CodingKeys: String, CodingKey {
        case subjectID = "subject_id"
        case subjectType = "subject_type"
        case rate
        case type
        case comment
        case tags
        case epStatus = "ep_status"
        case volStatus = "vol_status"
        case updatedAt = "updated_at"
        case isPrivate = "private"
        case subject
    }
}

struct BgmCollectionSubjectDTO: Codable, Identifiable, Sendable {
    let id: Int
    let type: Int
    let name: String
    let nameCN: String
    let shortSummary: String
    let date: String?
    let images: SubjectImages
    let volumes: Int
    let eps: Int
    let collectionTotal: Int
    let score: Double
    let rank: Int

    enum CodingKeys: String, CodingKey {
        case id
        case type
        case name
        case nameCN = "name_cn"
        case shortSummary = "short_summary"
        case date
        case images
        case volumes
        case eps
        case collectionTotal = "collection_total"
        case score
        case rank
    }
}

struct BgmUserEpisodeCollectionDTO: Codable, Identifiable, Sendable {
    let episode: BgmEpisodeInfo
    let type: Int
    let updatedAt: Int

    var id: Int { episode.id }

    enum CodingKeys: String, CodingKey {
        case episode
        case type
        case updatedAt = "updated_at"
    }

    nonisolated init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.episode = try container.decode(BgmEpisodeInfo.self, forKey: .episode)
        self.type = try container.decode(Int.self, forKey: .type)
        self.updatedAt = try container.decode(Int.self, forKey: .updatedAt)
    }

    nonisolated func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(episode, forKey: .episode)
        try container.encode(type, forKey: .type)
        try container.encode(updatedAt, forKey: .updatedAt)
    }

    nonisolated init(episode: BgmEpisodeInfo, type: Int, updatedAt: Int) {
        self.episode = episode
        self.type = type
        self.updatedAt = updatedAt
    }
}

// MARK: - Subject Infobox & Detail DTO (GET /v0/subjects/{subjectID})

nonisolated struct SubjectInfoboxKV: Codable, Sendable, Equatable {
    let k: String?
    let v: String

    enum CodingKeys: String, CodingKey {
        case k, v
    }

    init(k: String? = nil, v: String) {
        self.k = k
        self.v = v
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.k = try? container.decodeIfPresent(String.self, forKey: .k)
        self.v = (try? container.decode(String.self, forKey: .v)) ?? ""
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encodeIfPresent(k, forKey: .k)
        try container.encode(v, forKey: .v)
    }
}

nonisolated enum SubjectInfoboxValue: Codable, Sendable, Equatable {
    case string(String)
    case list([SubjectInfoboxKV])

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let stringValue = try? container.decode(String.self) {
            self = .string(stringValue)
        } else if let listValue = try? container.decode([SubjectInfoboxKV].self) {
            self = .list(listValue)
        } else {
            self = .string("")
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .string(let value):
            try container.encode(value)
        case .list(let list):
            try container.encode(list)
        }
    }
}

nonisolated struct SubjectInfoboxItemDTO: Codable, Sendable, Equatable {
    let key: String
    let value: SubjectInfoboxValue

    var displayText: String {
        switch value {
        case .string(let stringValue):
            return stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        case .list(let items):
            return items
                .map { $0.v.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
                .joined(separator: "、")
        }
    }

    enum CodingKeys: String, CodingKey {
        case key, value
    }

    init(key: String, value: SubjectInfoboxValue) {
        self.key = key
        self.value = value
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.key = (try? container.decode(String.self, forKey: .key)) ?? ""
        self.value = (try? container.decode(SubjectInfoboxValue.self, forKey: .value)) ?? .string("")
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(key, forKey: .key)
        try container.encode(value, forKey: .value)
    }
}

struct SubjectDetailDTO: Codable, Identifiable, Sendable {
    let id: Int
    let type: Int
    let name: String
    let nameCN: String
    let summary: String
    let nsfw: Bool
    let locked: Bool
    let date: String?
    let platform: String?
    let images: SubjectImages?
    let volumes: Int?
    let eps: Int?
    let totalEpisodes: Int?
    let rating: SubjectRating
    let collection: SubjectCollectionDTO?
    let tags: [SubjectTagDTO]?
    let metaTags: [String]?
    let infobox: [SubjectInfoboxItemDTO]?

    var info: String { summary }

    enum CodingKeys: String, CodingKey {
        case id, type, name, summary, nsfw, locked, date, platform, images, volumes, eps, rating, collection, tags, infobox
        case nameCN = "name_cn"
        case totalEpisodes = "total_episodes"
        case metaTags = "meta_tags"
    }

    nonisolated init(
        id: Int,
        type: Int = 2,
        name: String,
        nameCN: String = "",
        summary: String = "",
        nsfw: Bool = false,
        locked: Bool = false,
        date: String? = nil,
        platform: String? = nil,
        images: SubjectImages? = nil,
        volumes: Int? = nil,
        eps: Int? = nil,
        totalEpisodes: Int? = nil,
        rating: SubjectRating = SubjectRating(rank: 0, score: 0, total: 0),
        collection: SubjectCollectionDTO? = nil,
        tags: [SubjectTagDTO]? = nil,
        metaTags: [String]? = nil,
        infobox: [SubjectInfoboxItemDTO]? = nil
    ) {
        self.id = id
        self.type = type
        self.name = name
        self.nameCN = nameCN
        self.summary = summary
        self.nsfw = nsfw
        self.locked = locked
        self.date = date
        self.platform = platform
        self.images = images
        self.volumes = volumes
        self.eps = eps
        self.totalEpisodes = totalEpisodes
        self.rating = rating
        self.collection = collection
        self.tags = tags
        self.metaTags = metaTags
        self.infobox = infobox
    }

    nonisolated init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decode(Int.self, forKey: .id)
        self.type = try container.decode(Int.self, forKey: .type)
        self.name = try container.decode(String.self, forKey: .name)
        self.nameCN = (try? container.decode(String.self, forKey: .nameCN)) ?? ""
        self.summary = (try? container.decode(String.self, forKey: .summary)) ?? ""
        self.nsfw = (try? container.decode(Bool.self, forKey: .nsfw)) ?? false
        self.locked = (try? container.decode(Bool.self, forKey: .locked)) ?? false
        self.date = try? container.decode(String.self, forKey: .date)
        self.platform = try? container.decode(String.self, forKey: .platform)
        self.images = try? container.decodeIfPresent(SubjectImages.self, forKey: .images)
        self.volumes = try? container.decodeIfPresent(Int.self, forKey: .volumes)
        self.eps = try? container.decodeIfPresent(Int.self, forKey: .eps)
        self.totalEpisodes = try? container.decodeIfPresent(Int.self, forKey: .totalEpisodes)
        self.rating = (try? container.decode(SubjectRating.self, forKey: .rating)) ?? SubjectRating(rank: 0, score: 0, total: 0)
        self.collection = try? container.decodeIfPresent(SubjectCollectionDTO.self, forKey: .collection)
        self.tags = try? container.decodeIfPresent([SubjectTagDTO].self, forKey: .tags)
        self.metaTags = try? container.decodeIfPresent([String].self, forKey: .metaTags)
        self.infobox = try? container.decodeIfPresent([SubjectInfoboxItemDTO].self, forKey: .infobox)
    }

    nonisolated func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(type, forKey: .type)
        try container.encode(name, forKey: .name)
        try container.encode(nameCN, forKey: .nameCN)
        try container.encode(summary, forKey: .summary)
        try container.encode(nsfw, forKey: .nsfw)
        try container.encode(locked, forKey: .locked)
        try container.encodeIfPresent(date, forKey: .date)
        try container.encodeIfPresent(platform, forKey: .platform)
        try container.encodeIfPresent(images, forKey: .images)
        try container.encodeIfPresent(volumes, forKey: .volumes)
        try container.encodeIfPresent(eps, forKey: .eps)
        try container.encodeIfPresent(totalEpisodes, forKey: .totalEpisodes)
        try container.encode(rating, forKey: .rating)
        try container.encodeIfPresent(collection, forKey: .collection)
        try container.encodeIfPresent(tags, forKey: .tags)
        try container.encodeIfPresent(metaTags, forKey: .metaTags)
        try container.encodeIfPresent(infobox, forKey: .infobox)
    }
}

// API schema for SubjectCollection is object and fields are dynamic.
typealias SubjectCollectionDTO = [String: Int]

struct SubjectTagDTO: Codable, Sendable {
    let count: Int
    let name: String
}

// MARK: - Related Subjects (GET /v0/subjects/{subjectID}/subjects)
nonisolated struct BgmRelatedSubjectDTO: Codable, Identifiable, Sendable {
    let id: Int
    let type: Int
    let name: String
    let nameCN: String
    let relation: String
    let images: SubjectImages?

    var displayTitle: String {
        let trimmedCN = nameCN.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmedCN.isEmpty ? name : trimmedCN
    }

    var posterURL: URL? {
        for candidate in [images?.large, images?.common, images?.medium] {
            if let raw = candidate?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty {
                let secureRaw = raw.hasPrefix("http://")
                    ? "https://" + raw.dropFirst("http://".count)
                    : raw
                if let url = URL(string: secureRaw) {
                    return url
                }
            }
        }
        return nil
    }

    enum CodingKeys: String, CodingKey {
        case id, type, name, relation, images
        case nameCN = "name_cn"
    }

    init(
        id: Int,
        type: Int = 2,
        name: String,
        nameCN: String = "",
        relation: String = "",
        images: SubjectImages? = nil
    ) {
        self.id = id
        self.type = type
        self.name = name
        self.nameCN = nameCN
        self.relation = relation
        self.images = images
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decode(Int.self, forKey: .id)
        self.type = (try? container.decode(Int.self, forKey: .type)) ?? 0
        self.name = (try? container.decode(String.self, forKey: .name)) ?? ""
        self.nameCN = (try? container.decode(String.self, forKey: .nameCN)) ?? ""
        self.relation = (try? container.decode(String.self, forKey: .relation)) ?? ""
        self.images = try? container.decodeIfPresent(SubjectImages.self, forKey: .images)
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(type, forKey: .type)
        try container.encode(name, forKey: .name)
        try container.encode(nameCN, forKey: .nameCN)
        try container.encode(relation, forKey: .relation)
        try container.encodeIfPresent(images, forKey: .images)
    }
}


struct BgmEpisodeInfo: Codable, Sendable, Hashable {
    let id: Int
    let subjectId: Int
    let type: Int
    let ep: Double
    let sort: Double
    let name: String
    let nameCN: String
    let duration: String
    let durationSeconds: Int
    let airdate: String
    let comment: Int
    let desc: String
    let disc: Int

    enum CodingKeys: String, CodingKey {
        case id, type, ep, sort, name, duration, airdate, comment, desc, disc
        case nameCN = "name_cn"
        case subjectId = "subject_id"
        case durationSeconds = "duration_seconds"
    }

    nonisolated init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decode(Int.self, forKey: .id)
        self.subjectId = try container.decode(Int.self, forKey: .subjectId)
        self.type = try container.decode(Int.self, forKey: .type)
        self.ep = try container.decode(Double.self, forKey: .ep)
        self.sort = try container.decode(Double.self, forKey: .sort)
        self.name = try container.decode(String.self, forKey: .name)
        self.nameCN = try container.decode(String.self, forKey: .nameCN)
        self.duration = try container.decode(String.self, forKey: .duration)
        self.durationSeconds = try container.decode(Int.self, forKey: .durationSeconds)
        self.airdate = try container.decode(String.self, forKey: .airdate)
        self.comment = try container.decode(Int.self, forKey: .comment)
        self.desc = try container.decode(String.self, forKey: .desc)
        self.disc = try container.decode(Int.self, forKey: .disc)
    }

    nonisolated func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(subjectId, forKey: .subjectId)
        try container.encode(type, forKey: .type)
        try container.encode(ep, forKey: .ep)
        try container.encode(sort, forKey: .sort)
        try container.encode(name, forKey: .name)
        try container.encode(nameCN, forKey: .nameCN)
        try container.encode(duration, forKey: .duration)
        try container.encode(durationSeconds, forKey: .durationSeconds)
        try container.encode(airdate, forKey: .airdate)
        try container.encode(comment, forKey: .comment)
        try container.encode(desc, forKey: .desc)
        try container.encode(disc, forKey: .disc)
    }

    nonisolated init(id: Int, subjectId: Int, type: Int, ep: Double, sort: Double, name: String, nameCN: String, duration: String, durationSeconds: Int, airdate: String, comment: Int, desc: String, disc: Int) {
        self.id = id
        self.subjectId = subjectId
        self.type = type
        self.ep = ep
        self.sort = sort
        self.name = name
        self.nameCN = nameCN
        self.duration = duration
        self.durationSeconds = durationSeconds
        self.airdate = airdate
        self.comment = comment
        self.desc = desc
        self.disc = disc
    }
}

// MARK: - Search Subjects (POST /v0/search/subjects)

enum BangumiSearchSort: String, CaseIterable, Identifiable, Codable, Sendable {
    case match
    case heat
    case rank
    case score

    var id: String { rawValue }

    var displayTitle: String {
        switch self {
        case .match:
            return "匹配度"
        case .heat:
            return "热度"
        case .rank:
            return "排名"
        case .score:
            return "评分"
        }
    }
}

struct BangumiSearchSubjectsFilter: Encodable, Sendable {
    let type: [Int]?
    let tag: [String]?
    let airDate: [String]?
    let rating: [String]?
    let rank: [String]?
    let nsfw: Bool?

    enum CodingKeys: String, CodingKey {
        case type
        case tag
        case airDate = "air_date"
        case rating
        case rank
        case nsfw
    }

    init(
        type: [Int]? = [2],
        tag: [String]? = nil,
        airDate: [String]? = nil,
        rating: [String]? = nil,
        rank: [String]? = nil,
        nsfw: Bool? = false
    ) {
        self.type = type
        self.tag = tag
        self.airDate = airDate
        self.rating = rating
        self.rank = rank
        self.nsfw = nsfw
    }

    nonisolated func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encodeIfPresent(type, forKey: .type)
        try container.encodeIfPresent(tag, forKey: .tag)
        try container.encodeIfPresent(airDate, forKey: .airDate)
        try container.encodeIfPresent(rating, forKey: .rating)
        try container.encodeIfPresent(rank, forKey: .rank)
        try container.encodeIfPresent(nsfw, forKey: .nsfw)
    }
}

struct BangumiSearchSubjectsRequest: Encodable, Sendable {
    let keyword: String
    let sort: BangumiSearchSort
    let filter: BangumiSearchSubjectsFilter?

    enum CodingKeys: String, CodingKey {
        case keyword
        case sort
        case filter
    }

    nonisolated func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(keyword, forKey: .keyword)
        try container.encode(sort, forKey: .sort)
        try container.encodeIfPresent(filter, forKey: .filter)
    }
}

struct BangumiSearchSubjectDTO: Codable, Identifiable, Sendable {
    let id: Int
    let type: Int
    let name: String
    let nameCN: String
    let date: String?
    let platform: String?
    let summary: String
    let image: String?
    let images: SubjectImages?
    let rating: SubjectRating
    let eps: Int?
    let totalEpisodes: Int?
    let nsfw: Bool

    var displayTitle: String {
        let trimmedCN = nameCN.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedCN.isEmpty {
            return trimmedCN
        }
        return name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var posterURL: URL? {
        let candidates = [images?.large, images?.common, images?.medium, image]
        for candidate in candidates {
            guard let trimmed = candidate?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !trimmed.isEmpty,
                  let url = URL(string: trimmed) else {
                continue
            }
            return url
        }
        return nil
    }

    enum CodingKeys: String, CodingKey {
        case id
        case type
        case name
        case nameCN = "name_cn"
        case date
        case platform
        case summary
        case image
        case images
        case rating
        case eps
        case totalEpisodes = "total_episodes"
        case nsfw
    }

    nonisolated init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decode(Int.self, forKey: .id)
        self.type = (try? container.decode(Int.self, forKey: .type)) ?? 2
        self.name = (try? container.decode(String.self, forKey: .name)) ?? ""
        self.nameCN = (try? container.decode(String.self, forKey: .nameCN)) ?? ""
        self.date = try? container.decodeIfPresent(String.self, forKey: .date)
        self.platform = try? container.decodeIfPresent(String.self, forKey: .platform)
        self.summary = (try? container.decode(String.self, forKey: .summary)) ?? ""
        self.image = try? container.decodeIfPresent(String.self, forKey: .image)
        self.images = try? container.decodeIfPresent(SubjectImages.self, forKey: .images)
        self.rating = (try? container.decode(SubjectRating.self, forKey: .rating)) ?? SubjectRating(rank: 0, score: 0, total: 0)
        self.eps = try? container.decodeIfPresent(Int.self, forKey: .eps)
        self.totalEpisodes = try? container.decodeIfPresent(Int.self, forKey: .totalEpisodes)
        self.nsfw = (try? container.decode(Bool.self, forKey: .nsfw)) ?? false
    }

    nonisolated func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(type, forKey: .type)
        try container.encode(name, forKey: .name)
        try container.encode(nameCN, forKey: .nameCN)
        try container.encodeIfPresent(date, forKey: .date)
        try container.encodeIfPresent(platform, forKey: .platform)
        try container.encode(summary, forKey: .summary)
        try container.encodeIfPresent(image, forKey: .image)
        try container.encodeIfPresent(images, forKey: .images)
        try container.encode(rating, forKey: .rating)
        try container.encodeIfPresent(eps, forKey: .eps)
        try container.encodeIfPresent(totalEpisodes, forKey: .totalEpisodes)
        try container.encode(nsfw, forKey: .nsfw)
    }

    nonisolated init(
        id: Int,
        type: Int = 2,
        name: String,
        nameCN: String = "",
        date: String? = nil,
        platform: String? = nil,
        summary: String = "",
        image: String? = nil,
        images: SubjectImages? = nil,
        rating: SubjectRating = SubjectRating(rank: 0, score: 0, total: 0),
        eps: Int? = nil,
        totalEpisodes: Int? = nil,
        nsfw: Bool = false
    ) {
        self.id = id
        self.type = type
        self.name = name
        self.nameCN = nameCN
        self.date = date
        self.platform = platform
        self.summary = summary
        self.image = image
        self.images = images
        self.rating = rating
        self.eps = eps
        self.totalEpisodes = totalEpisodes
        self.nsfw = nsfw
    }
}

struct BangumiSearchSubjectsResponseDTO: Codable, Sendable {
    let data: [BangumiSearchSubjectDTO]
    let total: Int
    let limit: Int?
    let offset: Int?

    enum CodingKeys: String, CodingKey {
        case data
        case total
        case limit
        case offset
    }

    nonisolated init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let decodedData = (try? container.decodeIfPresent([BangumiSearchSubjectDTO].self, forKey: .data)) ?? []
        self.data = decodedData
        self.total = (try? container.decode(Int.self, forKey: .total)) ?? decodedData.count
        self.limit = try? container.decodeIfPresent(Int.self, forKey: .limit)
        self.offset = try? container.decodeIfPresent(Int.self, forKey: .offset)
    }

    nonisolated func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(data, forKey: .data)
        try container.encode(total, forKey: .total)
        try container.encodeIfPresent(limit, forKey: .limit)
        try container.encodeIfPresent(offset, forKey: .offset)
    }

    init(
        data: [BangumiSearchSubjectDTO],
        total: Int,
        limit: Int? = nil,
        offset: Int? = nil
    ) {
        self.data = data
        self.total = total
        self.limit = limit
        self.offset = offset
    }
}

// MARK: - Subject Search (POST /v0/search/subjects)

struct BgmSearchSubjectDTO: Codable, Identifiable, Sendable {
    let id: Int
    let type: Int
    let name: String
    let nameCN: String
    let summary: String
    let date: String?
    let platform: String?
    let images: SubjectImages?
    let score: Double
    let rank: Int
    let totalEpisodes: Int?

    var displayTitle: String {
        let trimmed = nameCN.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? name : trimmed
    }

    var posterURL: URL? {
        guard let raw = images?.large ?? images?.common ?? images?.medium, !raw.isEmpty else {
            return nil
        }
        return URL(string: raw)
    }

    enum CodingKeys: String, CodingKey {
        case id, type, name, summary, date, platform, images, score, rank, rating, eps
        case nameCN = "name_cn"
        case totalEpisodes = "total_episodes"
    }

    nonisolated init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decode(Int.self, forKey: .id)
        self.type = (try? container.decode(Int.self, forKey: .type)) ?? 2
        self.name = (try? container.decode(String.self, forKey: .name)) ?? ""
        self.nameCN = (try? container.decode(String.self, forKey: .nameCN)) ?? ""
        self.summary = (try? container.decode(String.self, forKey: .summary)) ?? ""
        self.date = try? container.decodeIfPresent(String.self, forKey: .date)
        self.platform = try? container.decodeIfPresent(String.self, forKey: .platform)
        self.images = try? container.decodeIfPresent(SubjectImages.self, forKey: .images)

        let rating = try? container.decodeIfPresent(SubjectRating.self, forKey: .rating)
        let directScore = try? container.decodeIfPresent(Double.self, forKey: .score)
        let directRank = try? container.decodeIfPresent(Int.self, forKey: .rank)
        self.score = directScore ?? rating?.score ?? 0
        self.rank = directRank ?? rating?.rank ?? 0

        let totalEps = try? container.decodeIfPresent(Int.self, forKey: .totalEpisodes)
        let eps = try? container.decodeIfPresent(Int.self, forKey: .eps)
        self.totalEpisodes = totalEps ?? eps
    }

    nonisolated func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(type, forKey: .type)
        try container.encode(name, forKey: .name)
        try container.encode(nameCN, forKey: .nameCN)
        try container.encode(summary, forKey: .summary)
        try container.encodeIfPresent(date, forKey: .date)
        try container.encodeIfPresent(platform, forKey: .platform)
        try container.encodeIfPresent(images, forKey: .images)
        try container.encode(score, forKey: .score)
        try container.encode(rank, forKey: .rank)
        try container.encodeIfPresent(totalEpisodes, forKey: .totalEpisodes)
    }

    nonisolated init(
        id: Int,
        type: Int = 2,
        name: String,
        nameCN: String = "",
        summary: String = "",
        date: String? = nil,
        platform: String? = nil,
        images: SubjectImages? = nil,
        score: Double = 0,
        rank: Int = 0,
        totalEpisodes: Int? = nil
    ) {
        self.id = id
        self.type = type
        self.name = name
        self.nameCN = nameCN
        self.summary = summary
        self.date = date
        self.platform = platform
        self.images = images
        self.score = score
        self.rank = rank
        self.totalEpisodes = totalEpisodes
    }
}

// MARK: - Cast & Staff (GET /v0/subjects/{id}/characters & /persons)

nonisolated struct BgmPersonImages: Codable, Sendable {
    let large: String?
    let medium: String?
    let small: String?
    let grid: String?

    var preferredURL: URL? {
        for candidate in [medium, large, grid, small] {
            if let raw = candidate?.trimmingCharacters(in: .whitespacesAndNewlines),
               !raw.isEmpty {
                let secureRaw = raw.hasPrefix("http://")
                    ? "https://" + raw.dropFirst("http://".count)
                    : raw
                if let url = URL(string: secureRaw) {
                    return url
                }
            }
        }
        return nil
    }
}

nonisolated struct BgmPersonActorDTO: Codable, Identifiable, Sendable {
    let id: Int
    let name: String
    let images: BgmPersonImages?

    nonisolated init(id: Int, name: String, images: BgmPersonImages? = nil) {
        self.id = id
        self.name = name
        self.images = images
    }

    nonisolated init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decode(Int.self, forKey: .id)
        self.name = (try? container.decode(String.self, forKey: .name)) ?? ""
        self.images = try? container.decodeIfPresent(BgmPersonImages.self, forKey: .images)
    }
}

nonisolated struct BgmRelatedCharacterDTO: Codable, Identifiable, Sendable {
    let id: Int
    let name: String
    let relation: String
    let images: BgmPersonImages?
    let actors: [BgmPersonActorDTO]

    var primaryActorName: String? {
        actors.first?.name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    enum CodingKeys: String, CodingKey {
        case id, name, relation, images, actors
    }

    nonisolated init(
        id: Int,
        name: String,
        relation: String = "",
        images: BgmPersonImages? = nil,
        actors: [BgmPersonActorDTO] = []
    ) {
        self.id = id
        self.name = name
        self.relation = relation
        self.images = images
        self.actors = actors
    }

    nonisolated init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decode(Int.self, forKey: .id)
        self.name = (try? container.decode(String.self, forKey: .name)) ?? ""
        self.relation = (try? container.decode(String.self, forKey: .relation)) ?? ""
        self.images = try? container.decodeIfPresent(BgmPersonImages.self, forKey: .images)
        self.actors = (try? container.decodeIfPresent([BgmPersonActorDTO].self, forKey: .actors)) ?? []
    }
}

nonisolated struct BgmRelatedPersonDTO: Codable, Identifiable, Sendable {
    let id: Int
    let name: String
    let relation: String
    let images: BgmPersonImages?
    let career: [String]
    let positionID: Int?

    var uniqueKey: String {
        if let positionID {
            return "\(positionID)-\(id)"
        }
        return "\(id)-\(relation)"
    }

    enum CodingKeys: String, CodingKey {
        case id, name, relation, images, career, positionID
    }

    nonisolated init(
        id: Int,
        name: String,
        relation: String = "",
        images: BgmPersonImages? = nil,
        career: [String] = [],
        positionID: Int? = nil
    ) {
        self.id = id
        self.name = name
        self.relation = relation
        self.images = images
        self.career = career
        self.positionID = positionID
    }

    nonisolated init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decode(Int.self, forKey: .id)
        self.name = (try? container.decode(String.self, forKey: .name)) ?? ""
        self.relation = (try? container.decode(String.self, forKey: .relation)) ?? ""
        self.images = try? container.decodeIfPresent(BgmPersonImages.self, forKey: .images)
        self.career = (try? container.decodeIfPresent([String].self, forKey: .career)) ?? []
        self.positionID = try? container.decodeIfPresent(Int.self, forKey: .positionID)
    }
}

// MARK: - Subject Comments / 吐槽 (GET https://next.bgm.tv/p1/subjects/{id}/comments)

struct BgmCommentUserDTO: Codable, Sendable {
    let id: Int
    let username: String
    let nickname: String
    let avatar: BgmPersonImages?

    var displayName: String {
        let trimmed = nickname.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? username : trimmed
    }

    enum CodingKeys: String, CodingKey {
        case id, username, nickname, avatar
    }

    nonisolated init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = (try? container.decode(Int.self, forKey: .id)) ?? 0
        self.username = (try? container.decode(String.self, forKey: .username)) ?? ""
        self.nickname = (try? container.decode(String.self, forKey: .nickname)) ?? ""
        self.avatar = try? container.decodeIfPresent(BgmPersonImages.self, forKey: .avatar)
    }
}

struct BgmSubjectCommentDTO: Codable, Identifiable, Sendable {
    let id: Int
    let rate: Int
    let comment: String
    let updatedAt: Int
    let type: Int
    let user: BgmCommentUserDTO

    var collectionLabel: String {
        switch type {
        case 1: return "想看"
        case 2: return "看过"
        case 3: return "在看"
        case 4: return "搁置"
        case 5: return "抛弃"
        default: return ""
        }
    }

    enum CodingKeys: String, CodingKey {
        case id, rate, comment, updatedAt, type, user
        case updatedAtSnake = "updated_at"
    }

    nonisolated init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let decodedUser = (try? container.decode(BgmCommentUserDTO.self, forKey: .user))
            ?? BgmCommentUserDTO(id: 0, username: "", nickname: "匿名用户", avatar: nil)
        let ts = (try? container.decode(Int.self, forKey: .updatedAt))
            ?? (try? container.decode(Int.self, forKey: .updatedAtSnake))
            ?? 0
        self.id = (try? container.decode(Int.self, forKey: .id)) ?? (decodedUser.id * 100_000 + (ts % 100_000))
        self.rate = (try? container.decode(Int.self, forKey: .rate)) ?? 0
        self.comment = (try? container.decode(String.self, forKey: .comment)) ?? ""
        self.updatedAt = ts
        self.type = (try? container.decode(Int.self, forKey: .type)) ?? 0
        self.user = decodedUser
    }

    nonisolated func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(rate, forKey: .rate)
        try container.encode(comment, forKey: .comment)
        try container.encode(updatedAt, forKey: .updatedAt)
        try container.encode(type, forKey: .type)
        try container.encode(user, forKey: .user)
    }
}

extension BgmCommentUserDTO {
    nonisolated init(id: Int, username: String, nickname: String, avatar: BgmPersonImages?) {
        self.id = id
        self.username = username
        self.nickname = nickname
        self.avatar = avatar
    }
}

// MARK: - Character Detail (p1)

private nonisolated func normalizedSecureImageURL(from candidates: [String?]) -> URL? {
    for candidate in candidates {
        guard let raw = candidate?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else {
            continue
        }
        let secureRaw = raw.hasPrefix("http://")
            ? "https://" + raw.dropFirst("http://".count)
            : raw
        if let url = URL(string: secureRaw) {
            return url
        }
    }
    return nil
}

extension BgmPersonImages {
    nonisolated var largePreferredURL: URL? {
        normalizedSecureImageURL(from: [large, medium, grid, small])
    }
}

nonisolated struct BgmCharacterInfoboxValueDTO: Codable, Sendable, Equatable {
    let k: String?
    let v: String

    enum CodingKeys: String, CodingKey {
        case k, v
    }

    init(k: String? = nil, v: String) {
        self.k = k
        self.v = v
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.k = try? container.decodeIfPresent(String.self, forKey: .k)
        self.v = (try? container.decode(String.self, forKey: .v)) ?? ""
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encodeIfPresent(k, forKey: .k)
        try container.encode(v, forKey: .v)
    }
}

nonisolated struct BgmCharacterInfoboxItemDTO: Codable, Sendable, Equatable {
    let key: String
    let values: [BgmCharacterInfoboxValueDTO]

    var displayText: String {
        values
            .map { $0.v.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: "、")
    }

    enum CodingKeys: String, CodingKey {
        case key, values
    }

    init(key: String, values: [BgmCharacterInfoboxValueDTO]) {
        self.key = key
        self.values = values
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.key = (try? container.decode(String.self, forKey: .key)) ?? ""
        self.values = (try? container.decodeIfPresent([BgmCharacterInfoboxValueDTO].self, forKey: .values)) ?? []
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(key, forKey: .key)
        try container.encode(values, forKey: .values)
    }
}

nonisolated struct BgmCharacterDetailDTO: Codable, Identifiable, Sendable {
    let id: Int
    let name: String
    let nameCN: String
    let role: Int
    let infobox: [BgmCharacterInfoboxItemDTO]
    let info: String
    let summary: String
    let images: BgmPersonImages?
    let comment: Int
    let collects: Int
    let lock: Bool
    let redirect: Int
    let nsfw: Bool

    var displayName: String {
        let trimmedCN = nameCN.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmedCN.isEmpty ? name.trimmingCharacters(in: .whitespacesAndNewlines) : trimmedCN
    }

    var portraitURL: URL? {
        images?.largePreferredURL
    }

    enum CodingKeys: String, CodingKey {
        case id, name, nameCN, role, infobox, info, summary, images, comment, collects, lock, redirect, nsfw
    }

    init(
        id: Int,
        name: String,
        nameCN: String = "",
        role: Int = 1,
        infobox: [BgmCharacterInfoboxItemDTO] = [],
        info: String = "",
        summary: String = "",
        images: BgmPersonImages? = nil,
        comment: Int = 0,
        collects: Int = 0,
        lock: Bool = false,
        redirect: Int = 0,
        nsfw: Bool = false
    ) {
        self.id = id
        self.name = name
        self.nameCN = nameCN
        self.role = role
        self.infobox = infobox
        self.info = info
        self.summary = summary
        self.images = images
        self.comment = comment
        self.collects = collects
        self.lock = lock
        self.redirect = redirect
        self.nsfw = nsfw
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decode(Int.self, forKey: .id)
        self.name = (try? container.decode(String.self, forKey: .name)) ?? ""
        self.nameCN = (try? container.decode(String.self, forKey: .nameCN)) ?? ""
        self.role = (try? container.decode(Int.self, forKey: .role)) ?? 1
        self.infobox = (try? container.decodeIfPresent([BgmCharacterInfoboxItemDTO].self, forKey: .infobox)) ?? []
        self.info = (try? container.decode(String.self, forKey: .info)) ?? ""
        self.summary = (try? container.decode(String.self, forKey: .summary)) ?? ""
        self.images = try? container.decodeIfPresent(BgmPersonImages.self, forKey: .images)
        self.comment = (try? container.decode(Int.self, forKey: .comment)) ?? 0
        self.collects = (try? container.decode(Int.self, forKey: .collects)) ?? 0
        self.lock = (try? container.decode(Bool.self, forKey: .lock)) ?? false
        self.redirect = (try? container.decode(Int.self, forKey: .redirect)) ?? 0
        self.nsfw = (try? container.decode(Bool.self, forKey: .nsfw)) ?? false
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(name, forKey: .name)
        try container.encode(nameCN, forKey: .nameCN)
        try container.encode(role, forKey: .role)
        try container.encode(infobox, forKey: .infobox)
        try container.encode(info, forKey: .info)
        try container.encode(summary, forKey: .summary)
        try container.encodeIfPresent(images, forKey: .images)
        try container.encode(comment, forKey: .comment)
        try container.encode(collects, forKey: .collects)
        try container.encode(lock, forKey: .lock)
        try container.encode(redirect, forKey: .redirect)
        try container.encode(nsfw, forKey: .nsfw)
    }
}

nonisolated enum BgmCharacterCastType: Int, Codable, Sendable, CaseIterable {
    case cv = 0
    case dub = 1
    case actor = 2
    case chineseDub = 3
    case japaneseDub = 4
    case englishDub = 5
    case koreanDub = 6

    var displayLabel: String {
        switch self {
        case .cv:
            return "CV"
        case .dub:
            return "配音"
        case .actor:
            return "演员"
        case .chineseDub:
            return "中配"
        case .japaneseDub:
            return "日配"
        case .englishDub:
            return "英配"
        case .koreanDub:
            return "韩配"
        }
    }

    var sortPriority: Int {
        rawValue
    }
}

nonisolated struct BgmSlimPersonDTO: Codable, Identifiable, Sendable {
    let id: Int
    let name: String
    let nameCN: String
    let type: Int
    let info: String
    let career: [String]
    let images: BgmPersonImages?
    let comment: Int
    let lock: Bool
    let nsfw: Bool

    var displayName: String {
        let trimmedCN = nameCN.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmedCN.isEmpty ? name.trimmingCharacters(in: .whitespacesAndNewlines) : trimmedCN
    }

    enum CodingKeys: String, CodingKey {
        case id, name, nameCN, type, info, career, images, comment, lock, nsfw
    }

    init(
        id: Int,
        name: String,
        nameCN: String = "",
        type: Int = 1,
        info: String = "",
        career: [String] = [],
        images: BgmPersonImages? = nil,
        comment: Int = 0,
        lock: Bool = false,
        nsfw: Bool = false
    ) {
        self.id = id
        self.name = name
        self.nameCN = nameCN
        self.type = type
        self.info = info
        self.career = career
        self.images = images
        self.comment = comment
        self.lock = lock
        self.nsfw = nsfw
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decode(Int.self, forKey: .id)
        self.name = (try? container.decode(String.self, forKey: .name)) ?? ""
        self.nameCN = (try? container.decode(String.self, forKey: .nameCN)) ?? ""
        self.type = (try? container.decode(Int.self, forKey: .type)) ?? 1
        self.info = (try? container.decode(String.self, forKey: .info)) ?? ""
        self.career = (try? container.decodeIfPresent([String].self, forKey: .career)) ?? []
        self.images = try? container.decodeIfPresent(BgmPersonImages.self, forKey: .images)
        self.comment = (try? container.decode(Int.self, forKey: .comment)) ?? 0
        self.lock = (try? container.decode(Bool.self, forKey: .lock)) ?? false
        self.nsfw = (try? container.decode(Bool.self, forKey: .nsfw)) ?? false
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(name, forKey: .name)
        try container.encode(nameCN, forKey: .nameCN)
        try container.encode(type, forKey: .type)
        try container.encode(info, forKey: .info)
        try container.encode(career, forKey: .career)
        try container.encodeIfPresent(images, forKey: .images)
        try container.encode(comment, forKey: .comment)
        try container.encode(lock, forKey: .lock)
        try container.encode(nsfw, forKey: .nsfw)
    }
}

nonisolated struct BgmCharacterCastDTO: Codable, Sendable {
    let person: BgmSlimPersonDTO
    let relation: Int
    let summary: String

    var castType: BgmCharacterCastType? {
        BgmCharacterCastType(rawValue: relation)
    }

    enum CodingKeys: String, CodingKey {
        case person, relation, summary
    }

    init(person: BgmSlimPersonDTO, relation: Int = 0, summary: String = "") {
        self.person = person
        self.relation = relation
        self.summary = summary
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.person = try container.decode(BgmSlimPersonDTO.self, forKey: .person)
        self.relation = (try? container.decode(Int.self, forKey: .relation)) ?? 0
        self.summary = (try? container.decode(String.self, forKey: .summary)) ?? ""
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(person, forKey: .person)
        try container.encode(relation, forKey: .relation)
        try container.encode(summary, forKey: .summary)
    }
}

nonisolated struct BgmCharacterSlimSubjectDTO: Codable, Identifiable, Sendable {
    let id: Int
    let name: String
    let nameCN: String
    let type: Int
    let info: String
    let locked: Bool
    let nsfw: Bool
    let rating: SubjectRating
    let images: SubjectImages?

    var displayTitle: String {
        let trimmedCN = nameCN.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmedCN.isEmpty ? name.trimmingCharacters(in: .whitespacesAndNewlines) : trimmedCN
    }

    var posterURL: URL? {
        normalizedSecureImageURL(from: [images?.large, images?.common, images?.medium])
    }

    enum CodingKeys: String, CodingKey {
        case id, name, nameCN, type, info, locked, nsfw, rating, images
    }

    init(
        id: Int,
        name: String,
        nameCN: String = "",
        type: Int = 2,
        info: String = "",
        locked: Bool = false,
        nsfw: Bool = false,
        rating: SubjectRating = SubjectRating(rank: 0, score: 0, total: 0),
        images: SubjectImages? = nil
    ) {
        self.id = id
        self.name = name
        self.nameCN = nameCN
        self.type = type
        self.info = info
        self.locked = locked
        self.nsfw = nsfw
        self.rating = rating
        self.images = images
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decode(Int.self, forKey: .id)
        self.name = (try? container.decode(String.self, forKey: .name)) ?? ""
        self.nameCN = (try? container.decode(String.self, forKey: .nameCN)) ?? ""
        self.type = (try? container.decode(Int.self, forKey: .type)) ?? 0
        self.info = (try? container.decode(String.self, forKey: .info)) ?? ""
        self.locked = (try? container.decode(Bool.self, forKey: .locked)) ?? false
        self.nsfw = (try? container.decode(Bool.self, forKey: .nsfw)) ?? false
        self.rating = (try? container.decode(SubjectRating.self, forKey: .rating)) ?? SubjectRating(rank: 0, score: 0, total: 0)
        self.images = try? container.decodeIfPresent(SubjectImages.self, forKey: .images)
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(name, forKey: .name)
        try container.encode(nameCN, forKey: .nameCN)
        try container.encode(type, forKey: .type)
        try container.encode(info, forKey: .info)
        try container.encode(locked, forKey: .locked)
        try container.encode(nsfw, forKey: .nsfw)
        try container.encode(rating, forKey: .rating)
        try container.encodeIfPresent(images, forKey: .images)
    }
}

nonisolated struct BgmCharacterSubjectDTO: Codable, Sendable {
    let subject: BgmCharacterSlimSubjectDTO
    let casts: [BgmCharacterCastDTO]
    let type: Int

    enum CodingKeys: String, CodingKey {
        case subject, casts, type
    }

    init(subject: BgmCharacterSlimSubjectDTO, casts: [BgmCharacterCastDTO] = [], type: Int) {
        self.subject = subject
        self.casts = casts
        self.type = type
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.subject = try container.decode(BgmCharacterSlimSubjectDTO.self, forKey: .subject)
        self.casts = (try? container.decodeIfPresent([BgmCharacterCastDTO].self, forKey: .casts)) ?? []
        self.type = (try? container.decode(Int.self, forKey: .type)) ?? 0
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(subject, forKey: .subject)
        try container.encode(casts, forKey: .casts)
        try container.encode(type, forKey: .type)
    }
}

nonisolated struct BgmSlimCharacterDTO: Codable, Identifiable, Sendable {
    let id: Int
    let name: String
    let nameCN: String
    let role: Int
    let info: String
    let images: BgmPersonImages?
    let comment: Int
    let lock: Bool
    let nsfw: Bool

    var displayName: String {
        let trimmedCN = nameCN.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmedCN.isEmpty ? name.trimmingCharacters(in: .whitespacesAndNewlines) : trimmedCN
    }

    enum CodingKeys: String, CodingKey {
        case id, name, nameCN, role, info, images, comment, lock, nsfw
    }

    init(
        id: Int,
        name: String,
        nameCN: String = "",
        role: Int = 1,
        info: String = "",
        images: BgmPersonImages? = nil,
        comment: Int = 0,
        lock: Bool = false,
        nsfw: Bool = false
    ) {
        self.id = id
        self.name = name
        self.nameCN = nameCN
        self.role = role
        self.info = info
        self.images = images
        self.comment = comment
        self.lock = lock
        self.nsfw = nsfw
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decode(Int.self, forKey: .id)
        self.name = (try? container.decode(String.self, forKey: .name)) ?? ""
        self.nameCN = (try? container.decode(String.self, forKey: .nameCN)) ?? ""
        self.role = (try? container.decode(Int.self, forKey: .role)) ?? 1
        self.info = (try? container.decode(String.self, forKey: .info)) ?? ""
        self.images = try? container.decodeIfPresent(BgmPersonImages.self, forKey: .images)
        self.comment = (try? container.decode(Int.self, forKey: .comment)) ?? 0
        self.lock = (try? container.decode(Bool.self, forKey: .lock)) ?? false
        self.nsfw = (try? container.decode(Bool.self, forKey: .nsfw)) ?? false
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(name, forKey: .name)
        try container.encode(nameCN, forKey: .nameCN)
        try container.encode(role, forKey: .role)
        try container.encode(info, forKey: .info)
        try container.encodeIfPresent(images, forKey: .images)
        try container.encode(comment, forKey: .comment)
        try container.encode(lock, forKey: .lock)
        try container.encode(nsfw, forKey: .nsfw)
    }
}

nonisolated struct BgmPersonRelationTypeDTO: Codable, Sendable, Equatable {
    let id: Int
    let cn: String
    let desc: String

    enum CodingKeys: String, CodingKey {
        case id, cn, desc
    }

    init(id: Int, cn: String = "", desc: String = "") {
        self.id = id
        self.cn = cn
        self.desc = desc
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = (try? container.decode(Int.self, forKey: .id)) ?? 0
        self.cn = (try? container.decode(String.self, forKey: .cn)) ?? ""
        self.desc = (try? container.decode(String.self, forKey: .desc)) ?? ""
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(cn, forKey: .cn)
        try container.encode(desc, forKey: .desc)
    }
}

nonisolated struct BgmCharacterRelationDTO: Codable, Sendable {
    let character: BgmSlimCharacterDTO
    let relation: BgmPersonRelationTypeDTO
    let spoiler: Bool
    let ended: Bool
    let comment: String

    var uniqueKey: String {
        "\(character.id)-\(relation.id)"
    }

    enum CodingKeys: String, CodingKey {
        case character, relation, spoiler, ended, comment
    }

    init(
        character: BgmSlimCharacterDTO,
        relation: BgmPersonRelationTypeDTO,
        spoiler: Bool = false,
        ended: Bool = false,
        comment: String = ""
    ) {
        self.character = character
        self.relation = relation
        self.spoiler = spoiler
        self.ended = ended
        self.comment = comment
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.character = try container.decode(BgmSlimCharacterDTO.self, forKey: .character)
        self.relation = (try? container.decode(BgmPersonRelationTypeDTO.self, forKey: .relation)) ?? BgmPersonRelationTypeDTO(id: 0)
        self.spoiler = (try? container.decode(Bool.self, forKey: .spoiler)) ?? false
        self.ended = (try? container.decode(Bool.self, forKey: .ended)) ?? false
        self.comment = (try? container.decode(String.self, forKey: .comment)) ?? ""
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(character, forKey: .character)
        try container.encode(relation, forKey: .relation)
        try container.encode(spoiler, forKey: .spoiler)
        try container.encode(ended, forKey: .ended)
        try container.encode(comment, forKey: .comment)
    }
}

nonisolated struct BgmCharacterCommentReplyDTO: Codable, Identifiable, Sendable {
    let id: Int
    let mainID: Int
    let creatorID: Int
    let relatedID: Int
    let createdAt: Int
    let content: String
    let state: Int
    let user: BgmCommentUserDTO?

    var authorDisplayName: String {
        user?.displayName ?? "匿名用户"
    }

    enum CodingKeys: String, CodingKey {
        case id, mainID, creatorID, relatedID, createdAt, content, state, user
    }

    init(
        id: Int,
        mainID: Int = 0,
        creatorID: Int = 0,
        relatedID: Int = 0,
        createdAt: Int = 0,
        content: String,
        state: Int = 0,
        user: BgmCommentUserDTO? = nil
    ) {
        self.id = id
        self.mainID = mainID
        self.creatorID = creatorID
        self.relatedID = relatedID
        self.createdAt = createdAt
        self.content = content
        self.state = state
        self.user = user
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = (try? container.decode(Int.self, forKey: .id)) ?? 0
        self.mainID = (try? container.decode(Int.self, forKey: .mainID)) ?? 0
        self.creatorID = (try? container.decode(Int.self, forKey: .creatorID)) ?? 0
        self.relatedID = (try? container.decode(Int.self, forKey: .relatedID)) ?? 0
        self.createdAt = (try? container.decode(Int.self, forKey: .createdAt)) ?? 0
        self.content = (try? container.decode(String.self, forKey: .content)) ?? ""
        self.state = (try? container.decode(Int.self, forKey: .state)) ?? 0
        self.user = try? container.decodeIfPresent(BgmCommentUserDTO.self, forKey: .user)
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(mainID, forKey: .mainID)
        try container.encode(creatorID, forKey: .creatorID)
        try container.encode(relatedID, forKey: .relatedID)
        try container.encode(createdAt, forKey: .createdAt)
        try container.encode(content, forKey: .content)
        try container.encode(state, forKey: .state)
        try container.encodeIfPresent(user, forKey: .user)
    }
}

nonisolated struct BgmCharacterCommentDTO: Codable, Identifiable, Sendable {
    let id: Int
    let mainID: Int
    let creatorID: Int
    let relatedID: Int
    let createdAt: Int
    let content: String
    let state: Int
    let user: BgmCommentUserDTO?
    let replies: [BgmCharacterCommentReplyDTO]

    var authorDisplayName: String {
        user?.displayName ?? "匿名用户"
    }

    var visibleReplies: [BgmCharacterCommentReplyDTO] {
        replies.filter {
            $0.state == 0 && !$0.content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
    }

    enum CodingKeys: String, CodingKey {
        case id, mainID, creatorID, relatedID, createdAt, content, state, user, replies
    }

    init(
        id: Int,
        mainID: Int = 0,
        creatorID: Int = 0,
        relatedID: Int = 0,
        createdAt: Int = 0,
        content: String,
        state: Int = 0,
        user: BgmCommentUserDTO? = nil,
        replies: [BgmCharacterCommentReplyDTO] = []
    ) {
        self.id = id
        self.mainID = mainID
        self.creatorID = creatorID
        self.relatedID = relatedID
        self.createdAt = createdAt
        self.content = content
        self.state = state
        self.user = user
        self.replies = replies
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = (try? container.decode(Int.self, forKey: .id)) ?? 0
        self.mainID = (try? container.decode(Int.self, forKey: .mainID)) ?? 0
        self.creatorID = (try? container.decode(Int.self, forKey: .creatorID)) ?? 0
        self.relatedID = (try? container.decode(Int.self, forKey: .relatedID)) ?? 0
        self.createdAt = (try? container.decode(Int.self, forKey: .createdAt)) ?? 0
        self.content = (try? container.decode(String.self, forKey: .content)) ?? ""
        self.state = (try? container.decode(Int.self, forKey: .state)) ?? 0
        self.user = try? container.decodeIfPresent(BgmCommentUserDTO.self, forKey: .user)
        self.replies = (try? container.decodeIfPresent([BgmCharacterCommentReplyDTO].self, forKey: .replies)) ?? []
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(mainID, forKey: .mainID)
        try container.encode(creatorID, forKey: .creatorID)
        try container.encode(relatedID, forKey: .relatedID)
        try container.encode(createdAt, forKey: .createdAt)
        try container.encode(content, forKey: .content)
        try container.encode(state, forKey: .state)
        try container.encodeIfPresent(user, forKey: .user)
        try container.encode(replies, forKey: .replies)
    }
}

typealias BgmEpisodeCommentDTO = BgmCharacterCommentDTO

// MARK: - Bangumi p1 Subject / Episode / Search / Collection Wire DTOs

nonisolated enum BgmP1ValueParser {
    /// 解析 `p1` 分集时长（支持 `HH:MM:SS`、`MM:SS`、`1h20m30s`、`24m` 等格式）为秒数。
    static func parseDurationSeconds(_ raw: String) -> Int {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !trimmed.isEmpty else { return 0 }

        if trimmed.contains(":") {
            let parts = trimmed.split(separator: ":").compactMap { Int($0) }
            if parts.count == 3 {
                return max(0, parts[0] * 3600 + parts[1] * 60 + parts[2])
            }
            if parts.count == 2 {
                return max(0, parts[0] * 60 + parts[1])
            }
        }

        let unitPatterns: [(String, Int)] = [
            (#"(\d+)\s*h"#, 3600),
            (#"(\d+)\s*m"#, 60),
            (#"(\d+)\s*s"#, 1),
            (#"(\d+)\s*小时"#, 3600),
            (#"(\d+)\s*分"#, 60),
            (#"(\d+)\s*秒"#, 1)
        ]
        var total = 0
        var matchedAny = false
        for (pattern, multiplier) in unitPatterns {
            if let regex = try? NSRegularExpression(pattern: pattern),
               let match = regex.firstMatch(in: trimmed, range: NSRange(trimmed.startIndex..., in: trimmed)),
               let range = Range(match.range(at: 1), in: trimmed),
               let value = Int(trimmed[range]) {
                total += value * multiplier
                matchedAny = true
            }
        }
        if matchedAny {
            return max(0, total)
        }

        if let seconds = Int(trimmed) {
            return max(0, seconds)
        }
        return 0
    }

    /// 从 `SlimSubject.info` 中提取放送/发售日期（如 `"24话 / 2008年10月4日 / ..."` → `"2008-10-04"`）。
    static func extractDateFromSubjectInfo(_ info: String) -> String? {
        let trimmed = info.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        if let regex = try? NSRegularExpression(pattern: #"(\d{4})年(\d{1,2})月(\d{1,2})日"#),
           let match = regex.firstMatch(in: trimmed, range: NSRange(trimmed.startIndex..., in: trimmed)),
           let yRange = Range(match.range(at: 1), in: trimmed),
           let mRange = Range(match.range(at: 2), in: trimmed),
           let dRange = Range(match.range(at: 3), in: trimmed),
           let y = Int(trimmed[yRange]),
           let m = Int(trimmed[mRange]),
           let d = Int(trimmed[dRange]) {
            return String(format: "%04d-%02d-%02d", y, m, d)
        }

        if let regex = try? NSRegularExpression(pattern: #"(\d{4})-(\d{2})-(\d{2})"#),
           let match = regex.firstMatch(in: trimmed, range: NSRange(trimmed.startIndex..., in: trimmed)),
           let range = Range(match.range(at: 0), in: trimmed) {
            return String(trimmed[range])
        }

        if let regex = try? NSRegularExpression(pattern: #"(\d{4})年(\d{1,2})月"#),
           let match = regex.firstMatch(in: trimmed, range: NSRange(trimmed.startIndex..., in: trimmed)),
           let yRange = Range(match.range(at: 1), in: trimmed),
           let mRange = Range(match.range(at: 2), in: trimmed),
           let y = Int(trimmed[yRange]),
           let m = Int(trimmed[mRange]) {
            return String(format: "%04d-%02d", y, m)
        }

        return nil
    }

    /// 从 `SlimSubject.info` 中提取话数（如 `"24话 / ..."` → `24`）。
    static func extractEpisodeCountFromSubjectInfo(_ info: String) -> Int? {
        let trimmed = info.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              let regex = try? NSRegularExpression(pattern: #"(\d+)\s*[话話]"#),
              let match = regex.firstMatch(in: trimmed, range: NSRange(trimmed.startIndex..., in: trimmed)),
              let range = Range(match.range(at: 1), in: trimmed),
              let count = Int(trimmed[range]),
              count > 0 else {
            return nil
        }
        return count
    }

    static func formatUnixTimestampISO8601(_ timestamp: Int) -> String {
        guard timestamp > 0 else { return "" }
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        return formatter.string(from: Date(timeIntervalSince1970: TimeInterval(timestamp)))
    }
}

nonisolated struct BgmSubjectWithInterestResult: Sendable {
    let subject: SubjectDetailDTO
    let interest: UserSubjectCollectionDTO?
}

nonisolated struct BgmEpisodesWithCollectionsResult: Sendable {
    let episodes: [BgmEpisodeInfo]
    let total: Int
    let userEpisodeCollections: [BgmUserEpisodeCollectionDTO]
}

nonisolated struct BgmP1SubjectAirtimeDTO: Codable, Sendable {
    let date: String
    let year: Int
    let month: Int
    let weekday: Int

    enum CodingKeys: String, CodingKey {
        case date, year, month, weekday
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.date = (try? container.decode(String.self, forKey: .date)) ?? ""
        self.year = (try? container.decode(Int.self, forKey: .year)) ?? 0
        self.month = (try? container.decode(Int.self, forKey: .month)) ?? 0
        self.weekday = (try? container.decode(Int.self, forKey: .weekday)) ?? 0
    }
}

nonisolated struct BgmP1SubjectPlatformDTO: Codable, Sendable {
    let id: Int
    let type: String
    let typeCN: String
    let alias: String

    var displayName: String {
        let trimmedCN = typeCN.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmedCN.isEmpty ? type.trimmingCharacters(in: .whitespacesAndNewlines) : trimmedCN
    }

    enum CodingKeys: String, CodingKey {
        case id, type, typeCN, alias
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = (try? container.decode(Int.self, forKey: .id)) ?? 0
        self.type = (try? container.decode(String.self, forKey: .type)) ?? ""
        self.typeCN = (try? container.decode(String.self, forKey: .typeCN)) ?? ""
        self.alias = (try? container.decode(String.self, forKey: .alias)) ?? ""
    }
}

nonisolated struct BgmP1SubjectInterestDTO: Codable, Sendable {
    let id: Int
    let rate: Int
    let type: Int
    let comment: String
    let tags: [String]
    let epStatus: Int
    let volStatus: Int
    let isPrivate: Bool
    let updatedAt: Int

    enum CodingKeys: String, CodingKey {
        case id, rate, type, comment, tags, epStatus, volStatus, updatedAt
        case isPrivate = "private"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = (try? container.decode(Int.self, forKey: .id)) ?? 0
        self.rate = (try? container.decode(Int.self, forKey: .rate)) ?? 0
        self.type = (try? container.decode(Int.self, forKey: .type)) ?? 0
        self.comment = (try? container.decode(String.self, forKey: .comment)) ?? ""
        self.tags = (try? container.decodeIfPresent([String].self, forKey: .tags)) ?? []
        self.epStatus = (try? container.decode(Int.self, forKey: .epStatus)) ?? 0
        self.volStatus = (try? container.decode(Int.self, forKey: .volStatus)) ?? 0
        self.isPrivate = (try? container.decode(Bool.self, forKey: .isPrivate)) ?? false
        self.updatedAt = (try? container.decode(Int.self, forKey: .updatedAt)) ?? 0
    }
}

nonisolated struct BgmP1SubjectDTO: Codable, Identifiable, Sendable {
    let id: Int
    let type: Int
    let name: String
    let nameCN: String
    let summary: String
    let info: String
    let nsfw: Bool
    let locked: Bool
    let airtime: BgmP1SubjectAirtimeDTO?
    let platform: BgmP1SubjectPlatformDTO?
    let images: SubjectImages?
    let volumes: Int
    let eps: Int
    let rating: SubjectRating
    let collection: SubjectCollectionDTO?
    let tags: [SubjectTagDTO]
    let metaTags: [String]
    let infobox: [BgmCharacterInfoboxItemDTO]
    let interest: BgmP1SubjectInterestDTO?

    enum CodingKeys: String, CodingKey {
        case id, type, name, nameCN, summary, info, nsfw, locked, airtime, platform, images, volumes, eps, rating, collection, tags, metaTags, infobox, interest
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decode(Int.self, forKey: .id)
        self.type = (try? container.decode(Int.self, forKey: .type)) ?? 2
        self.name = (try? container.decode(String.self, forKey: .name)) ?? ""
        self.nameCN = (try? container.decode(String.self, forKey: .nameCN)) ?? ""
        self.summary = (try? container.decode(String.self, forKey: .summary)) ?? ""
        self.info = (try? container.decode(String.self, forKey: .info)) ?? ""
        self.nsfw = (try? container.decode(Bool.self, forKey: .nsfw)) ?? false
        self.locked = (try? container.decode(Bool.self, forKey: .locked)) ?? false
        self.airtime = try? container.decodeIfPresent(BgmP1SubjectAirtimeDTO.self, forKey: .airtime)
        self.platform = try? container.decodeIfPresent(BgmP1SubjectPlatformDTO.self, forKey: .platform)
        self.images = try? container.decodeIfPresent(SubjectImages.self, forKey: .images)
        self.volumes = (try? container.decode(Int.self, forKey: .volumes)) ?? 0
        self.eps = (try? container.decode(Int.self, forKey: .eps)) ?? 0
        self.rating = (try? container.decode(SubjectRating.self, forKey: .rating)) ?? SubjectRating(rank: 0, score: 0, total: 0)
        self.collection = try? container.decodeIfPresent(SubjectCollectionDTO.self, forKey: .collection)
        self.tags = (try? container.decodeIfPresent([SubjectTagDTO].self, forKey: .tags)) ?? []
        self.metaTags = (try? container.decodeIfPresent([String].self, forKey: .metaTags)) ?? []
        self.infobox = (try? container.decodeIfPresent([BgmCharacterInfoboxItemDTO].self, forKey: .infobox)) ?? []
        self.interest = try? container.decodeIfPresent(BgmP1SubjectInterestDTO.self, forKey: .interest)
    }

    func toSubjectDetailDTO() -> SubjectDetailDTO {
        let resolvedDate = airtime?.date.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedPlatform = platform?.displayName
        let mappedInfobox: [SubjectInfoboxItemDTO] = infobox.map { item in
            if item.values.count == 1, item.values[0].k == nil {
                return SubjectInfoboxItemDTO(key: item.key, value: .string(item.values[0].v))
            }
            return SubjectInfoboxItemDTO(
                key: item.key,
                value: .list(item.values.map { SubjectInfoboxKV(k: $0.k, v: $0.v) })
            )
        }

        return SubjectDetailDTO(
            id: id,
            type: type,
            name: name,
            nameCN: nameCN,
            summary: summary.isEmpty ? info : summary,
            nsfw: nsfw,
            locked: locked,
            date: (resolvedDate?.isEmpty == false) ? resolvedDate : nil,
            platform: (resolvedPlatform?.isEmpty == false) ? resolvedPlatform : nil,
            images: images,
            volumes: volumes > 0 ? volumes : nil,
            eps: eps > 0 ? eps : nil,
            totalEpisodes: eps > 0 ? eps : nil,
            rating: rating,
            collection: collection,
            tags: tags.isEmpty ? nil : tags,
            metaTags: metaTags.isEmpty ? nil : metaTags,
            infobox: mappedInfobox.isEmpty ? nil : mappedInfobox
        )
    }

    func toUserSubjectCollectionDTO() -> UserSubjectCollectionDTO? {
        guard let interest else { return nil }
        let fallbackImages = SubjectImages(large: "", common: "", medium: "", small: "", grid: "")
        let collectionSubject = BgmCollectionSubjectDTO(
            id: id,
            type: type,
            name: name,
            nameCN: nameCN,
            shortSummary: summary.isEmpty ? info : summary,
            date: airtime?.date.isEmpty == false ? airtime?.date : nil,
            images: images ?? fallbackImages,
            volumes: volumes,
            eps: eps,
            collectionTotal: collection?.values.reduce(0, +) ?? 0,
            score: rating.score,
            rank: rating.rank
        )
        return UserSubjectCollectionDTO(
            subjectID: id,
            subjectType: type,
            rate: interest.rate,
            type: interest.type,
            comment: interest.comment.isEmpty ? nil : interest.comment,
            tags: interest.tags,
            epStatus: interest.epStatus,
            volStatus: interest.volStatus,
            updatedAt: BgmP1ValueParser.formatUnixTimestampISO8601(interest.updatedAt),
            isPrivate: interest.isPrivate,
            subject: collectionSubject
        )
    }
}

nonisolated struct BgmP1EpisodeCollectionDTO: Codable, Sendable {
    let status: Int
    let updatedAt: Int?

    enum CodingKeys: String, CodingKey {
        case status, updatedAt
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.status = (try? container.decode(Int.self, forKey: .status)) ?? 0
        self.updatedAt = try? container.decodeIfPresent(Int.self, forKey: .updatedAt)
    }
}

nonisolated struct BgmP1EpisodeDTO: Codable, Identifiable, Sendable {
    let id: Int
    let subjectID: Int
    let sort: Double
    let type: Int
    let disc: Int
    let name: String
    let nameCN: String
    let duration: String
    let airdate: String
    let comment: Int
    let desc: String
    let collection: BgmP1EpisodeCollectionDTO?

    enum CodingKeys: String, CodingKey {
        case id, subjectID, sort, type, disc, name, nameCN, duration, airdate, comment, desc, collection
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decode(Int.self, forKey: .id)
        self.subjectID = (try? container.decode(Int.self, forKey: .subjectID)) ?? 0
        self.sort = (try? container.decode(Double.self, forKey: .sort)) ?? 0
        self.type = (try? container.decode(Int.self, forKey: .type)) ?? 0
        self.disc = (try? container.decode(Int.self, forKey: .disc)) ?? 0
        self.name = (try? container.decode(String.self, forKey: .name)) ?? ""
        self.nameCN = (try? container.decode(String.self, forKey: .nameCN)) ?? ""
        self.duration = (try? container.decode(String.self, forKey: .duration)) ?? ""
        self.airdate = (try? container.decode(String.self, forKey: .airdate)) ?? ""
        self.comment = (try? container.decode(Int.self, forKey: .comment)) ?? 0
        self.desc = (try? container.decode(String.self, forKey: .desc)) ?? ""
        self.collection = try? container.decodeIfPresent(BgmP1EpisodeCollectionDTO.self, forKey: .collection)
    }

    func toEpisodeInfo(ep: Double? = nil) -> BgmEpisodeInfo {
        BgmEpisodeInfo(
            id: id,
            subjectId: subjectID,
            type: type,
            ep: ep ?? sort,
            sort: sort,
            name: name,
            nameCN: nameCN,
            duration: duration,
            durationSeconds: BgmP1ValueParser.parseDurationSeconds(duration),
            airdate: airdate,
            comment: comment,
            desc: desc,
            disc: disc
        )
    }

    func toUserEpisodeCollectionDTO(ep: Double? = nil) -> BgmUserEpisodeCollectionDTO? {
        guard let collection else { return nil }
        return BgmUserEpisodeCollectionDTO(
            episode: toEpisodeInfo(ep: ep),
            type: collection.status,
            updatedAt: collection.updatedAt ?? 0
        )
    }
}

nonisolated struct BgmP1SubjectRelationTypeDTO: Codable, Sendable {
    let id: Int
    let cn: String
    let en: String
    let jp: String

    enum CodingKeys: String, CodingKey {
        case id, cn, en, jp
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = (try? container.decode(Int.self, forKey: .id)) ?? 0
        self.cn = (try? container.decode(String.self, forKey: .cn)) ?? ""
        self.en = (try? container.decode(String.self, forKey: .en)) ?? ""
        self.jp = (try? container.decode(String.self, forKey: .jp)) ?? ""
    }
}

nonisolated struct BgmP1SubjectRelationDTO: Codable, Sendable {
    let subject: BgmCharacterSlimSubjectDTO
    let relation: BgmP1SubjectRelationTypeDTO
    let order: Int

    enum CodingKeys: String, CodingKey {
        case subject, relation, order
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.subject = try container.decode(BgmCharacterSlimSubjectDTO.self, forKey: .subject)
        self.relation = try container.decode(BgmP1SubjectRelationTypeDTO.self, forKey: .relation)
        self.order = (try? container.decode(Int.self, forKey: .order)) ?? 0
    }

    func toRelatedSubjectDTO() -> BgmRelatedSubjectDTO {
        let relationLabel = relation.cn.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? relation.en.trimmingCharacters(in: .whitespacesAndNewlines)
            : relation.cn.trimmingCharacters(in: .whitespacesAndNewlines)
        return BgmRelatedSubjectDTO(
            id: subject.id,
            type: subject.type,
            name: subject.name,
            nameCN: subject.nameCN,
            relation: relationLabel,
            images: subject.images
        )
    }
}

nonisolated struct BgmP1SubjectCharacterDTO: Codable, Sendable {
    let character: BgmSlimCharacterDTO
    let casts: [BgmCharacterCastDTO]
    let type: Int
    let order: Int

    enum CodingKeys: String, CodingKey {
        case character, casts, type, order
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.character = try container.decode(BgmSlimCharacterDTO.self, forKey: .character)
        self.casts = (try? container.decodeIfPresent([BgmCharacterCastDTO].self, forKey: .casts)) ?? []
        self.type = (try? container.decode(Int.self, forKey: .type)) ?? 0
        self.order = (try? container.decode(Int.self, forKey: .order)) ?? 0
    }

    func toRelatedCharacterDTO() -> BgmRelatedCharacterDTO {
        let relationLabel: String
        switch type {
        case 1: relationLabel = "主角"
        case 2: relationLabel = "配角"
        case 3: relationLabel = "客串"
        default: relationLabel = ""
        }

        let orderedActors = casts
            .enumerated()
            .sorted { lhs, rhs in
                let lp = lhs.element.castType?.sortPriority ?? Int.max
                let rp = rhs.element.castType?.sortPriority ?? Int.max
                if lp != rp { return lp < rp }
                return lhs.offset < rhs.offset
            }
            .map { pair in
                BgmPersonActorDTO(
                    id: pair.element.person.id,
                    name: pair.element.person.displayName,
                    images: pair.element.person.images
                )
            }

        return BgmRelatedCharacterDTO(
            id: character.id,
            name: character.displayName,
            relation: relationLabel,
            images: character.images,
            actors: orderedActors
        )
    }
}

nonisolated struct BgmP1StaffPositionTypeDTO: Codable, Sendable {
    let id: Int
    let cn: String
    let en: String
    let jp: String

    enum CodingKeys: String, CodingKey {
        case id, cn, en, jp
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = (try? container.decode(Int.self, forKey: .id)) ?? 0
        self.cn = (try? container.decode(String.self, forKey: .cn)) ?? ""
        self.en = (try? container.decode(String.self, forKey: .en)) ?? ""
        self.jp = (try? container.decode(String.self, forKey: .jp)) ?? ""
    }
}

nonisolated struct BgmP1SubjectPositionStaffDTO: Codable, Sendable {
    let person: BgmSlimPersonDTO
    let summary: String
    let appearEps: String

    enum CodingKeys: String, CodingKey {
        case person, summary, appearEps
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.person = try container.decode(BgmSlimPersonDTO.self, forKey: .person)
        self.summary = (try? container.decode(String.self, forKey: .summary)) ?? ""
        self.appearEps = (try? container.decode(String.self, forKey: .appearEps)) ?? ""
    }
}

nonisolated struct BgmP1SubjectPositionDTO: Codable, Sendable {
    let position: BgmP1StaffPositionTypeDTO
    let staffs: [BgmP1SubjectPositionStaffDTO]

    enum CodingKeys: String, CodingKey {
        case position, staffs
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.position = try container.decode(BgmP1StaffPositionTypeDTO.self, forKey: .position)
        self.staffs = (try? container.decodeIfPresent([BgmP1SubjectPositionStaffDTO].self, forKey: .staffs)) ?? []
    }

    func toRelatedPersonDTOs() -> [BgmRelatedPersonDTO] {
        let cn = position.cn.trimmingCharacters(in: .whitespacesAndNewlines)
        let en = position.en.trimmingCharacters(in: .whitespacesAndNewlines)
        let relationLabel = cn.isEmpty ? en : cn

        return staffs.map { entry in
            BgmRelatedPersonDTO(
                id: entry.person.id,
                name: entry.person.displayName,
                relation: relationLabel,
                images: entry.person.images,
                career: entry.person.career,
                positionID: position.id
            )
        }
    }
}

nonisolated struct BgmSubjectStaffPageResult: Sendable {
    let persons: [BgmRelatedPersonDTO]
    let rawCount: Int
    let total: Int
}

nonisolated struct BgmRelatedSubjectsCursor: Equatable, Sendable {
    static let defaultTypeOrder: [Int] = [2, 1, 3, 4, 6]

    let typeOrder: [Int]
    var typeIndex: Int
    var offset: Int

    var hasMore: Bool {
        typeIndex < typeOrder.count
    }

    var currentType: Int? {
        guard typeIndex < typeOrder.count else { return nil }
        return typeOrder[typeIndex]
    }

    init(typeOrder: [Int] = Self.defaultTypeOrder, typeIndex: Int = 0, offset: Int = 0) {
        self.typeOrder = typeOrder
        self.typeIndex = max(0, typeIndex)
        self.offset = max(0, offset)
    }

    mutating func advance(receivedCount: Int, total: Int) {
        guard typeIndex < typeOrder.count else { return }
        let nextOffset = offset + receivedCount
        if receivedCount > 0 && nextOffset < total {
            offset = nextOffset
        } else {
            typeIndex += 1
            offset = 0
        }
    }
}

nonisolated struct BgmRelatedSubjectsBatchResult: Sendable {
    let items: [BgmRelatedSubjectDTO]
    let nextCursor: BgmRelatedSubjectsCursor
}

nonisolated struct BgmP1SearchSubjectFilter: Encodable, Sendable {
    let type: [Int]?
    let tags: [String]?
    let metaTags: [String]?
    let date: [String]?
    let rating: [String]?
    let rank: [String]?
    let nsfw: Bool?

    enum CodingKeys: String, CodingKey {
        case type, tags, metaTags, date, rating, rank, nsfw
    }

    init(
        type: [Int]? = [2],
        tags: [String]? = nil,
        metaTags: [String]? = nil,
        date: [String]? = nil,
        rating: [String]? = nil,
        rank: [String]? = nil,
        nsfw: Bool? = false
    ) {
        self.type = type
        self.tags = tags
        self.metaTags = metaTags
        self.date = date
        self.rating = rating
        self.rank = rank
        self.nsfw = nsfw
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encodeIfPresent(type, forKey: .type)
        try container.encodeIfPresent(tags, forKey: .tags)
        try container.encodeIfPresent(metaTags, forKey: .metaTags)
        try container.encodeIfPresent(date, forKey: .date)
        try container.encodeIfPresent(rating, forKey: .rating)
        try container.encodeIfPresent(rank, forKey: .rank)
        try container.encodeIfPresent(nsfw, forKey: .nsfw)
    }
}

nonisolated struct BgmP1SearchSubjectRequest: Encodable, Sendable {
    let keyword: String
    let sort: String
    let filter: BgmP1SearchSubjectFilter?

    enum CodingKeys: String, CodingKey {
        case keyword, sort, filter
    }

    init(keyword: String, sort: String, filter: BgmP1SearchSubjectFilter?) {
        self.keyword = keyword
        self.sort = sort
        self.filter = filter
    }
}

nonisolated struct BgmP1SearchSlimSubjectDTO: Codable, Identifiable, Sendable {
    let id: Int
    let name: String
    let nameCN: String
    let type: Int
    let info: String
    let locked: Bool
    let nsfw: Bool
    let rating: SubjectRating
    let images: SubjectImages?
    let platform: BgmP1SubjectPlatformDTO?

    enum CodingKeys: String, CodingKey {
        case id, name, nameCN, type, info, locked, nsfw, rating, images, platform
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decode(Int.self, forKey: .id)
        self.name = (try? container.decode(String.self, forKey: .name)) ?? ""
        self.nameCN = (try? container.decode(String.self, forKey: .nameCN)) ?? ""
        self.type = (try? container.decode(Int.self, forKey: .type)) ?? 2
        self.info = (try? container.decode(String.self, forKey: .info)) ?? ""
        self.locked = (try? container.decode(Bool.self, forKey: .locked)) ?? false
        self.nsfw = (try? container.decode(Bool.self, forKey: .nsfw)) ?? false
        self.rating = (try? container.decode(SubjectRating.self, forKey: .rating)) ?? SubjectRating(rank: 0, score: 0, total: 0)
        self.images = try? container.decodeIfPresent(SubjectImages.self, forKey: .images)
        self.platform = try? container.decodeIfPresent(BgmP1SubjectPlatformDTO.self, forKey: .platform)
    }

    func toBangumiSearchSubjectDTO() -> BangumiSearchSubjectDTO {
        let resolvedPlatform = platform?.displayName
        let epCount = BgmP1ValueParser.extractEpisodeCountFromSubjectInfo(info)
        return BangumiSearchSubjectDTO(
            id: id,
            type: type,
            name: name,
            nameCN: nameCN,
            date: BgmP1ValueParser.extractDateFromSubjectInfo(info),
            platform: (resolvedPlatform?.isEmpty == false) ? resolvedPlatform : nil,
            summary: info,
            image: images?.large,
            images: images,
            rating: rating,
            eps: epCount,
            totalEpisodes: epCount,
            nsfw: nsfw
        )
    }

    func toBgmSearchSubjectDTO() -> BgmSearchSubjectDTO {
        let resolvedPlatform = platform?.displayName
        let epCount = BgmP1ValueParser.extractEpisodeCountFromSubjectInfo(info)
        return BgmSearchSubjectDTO(
            id: id,
            type: type,
            name: name,
            nameCN: nameCN,
            summary: info,
            date: BgmP1ValueParser.extractDateFromSubjectInfo(info),
            platform: (resolvedPlatform?.isEmpty == false) ? resolvedPlatform : nil,
            images: images,
            score: rating.score,
            rank: rating.rank,
            totalEpisodes: epCount
        )
    }
}
