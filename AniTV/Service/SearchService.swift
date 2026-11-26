//
//  SearchService.swift
//  AniTV
//
//  Created by Codex on 2026/11/25.
//

import Foundation

struct SearchSubjectsPage: Sendable {
    let items: [HomePosterItem]
    let suggestions: [String]
    let total: Int
    let receivedCount: Int
}

struct SearchService: Sendable {
    private let bgmRepository = BangumiRepository()

    static func normalizeKeyword(_ raw: String) -> String {
        raw.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func exactBgmID(from normalizedKeyword: String) -> Int? {
        guard !normalizedKeyword.isEmpty,
              normalizedKeyword.allSatisfy({ $0.isASCII && $0.isNumber }),
              let value = Int(normalizedKeyword),
              value > 0 else {
            return nil
        }
        return value
    }

    static func extractSuggestions(
        from subjects: [BangumiSearchSubjectDTO],
        pinnedTitle: String? = nil,
        limit: Int = 8
    ) -> [String] {
        guard limit > 0 else { return [] }

        var suggestions: [String] = []
        var seen: Set<String> = []

        if let pinned = pinnedTitle?.trimmingCharacters(in: .whitespacesAndNewlines),
           !pinned.isEmpty,
           seen.insert(pinned).inserted {
            suggestions.append(pinned)
        }

        for subject in subjects {
            let candidate = subject.displayTitle.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !candidate.isEmpty, seen.insert(candidate).inserted else {
                continue
            }
            suggestions.append(candidate)
            if suggestions.count >= limit {
                break
            }
        }

        return Array(suggestions.prefix(limit))
    }

    static func makePosterItem(from subject: BangumiSearchSubjectDTO) -> HomePosterItem {
        let title = subject.displayTitle.isEmpty ? "BGM #\(subject.id)" : subject.displayTitle
        let subtitle: String
        if subject.rating.score > 0 {
            subtitle = "评分 \(String(format: "%.1f", subject.rating.score))"
        } else if let date = subject.date?.trimmingCharacters(in: .whitespacesAndNewlines), !date.isEmpty {
            subtitle = date
        } else if let platform = subject.platform?.trimmingCharacters(in: .whitespacesAndNewlines), !platform.isEmpty {
            subtitle = platform
        } else {
            subtitle = ""
        }

        return HomePosterItem(
            id: subject.id,
            title: title,
            subtitle: subtitle,
            posterURL: subject.posterURL,
            isNSFW: subject.nsfw
        )
    }

    static func makePosterItem(from detail: SubjectDetailDTO) -> HomePosterItem {
        let trimmedCN = detail.nameCN.trimmingCharacters(in: .whitespacesAndNewlines)
        let title = !trimmedCN.isEmpty ? trimmedCN : detail.name.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedTitle = title.isEmpty ? "BGM #\(detail.id)" : title

        let subtitle: String
        if detail.rating.score > 0 {
            subtitle = "BGM #\(detail.id) · 评分 \(String(format: "%.1f", detail.rating.score))"
        } else {
            subtitle = "BGM #\(detail.id)"
        }

        let posterURL: URL? = {
            let candidates = [detail.images?.large, detail.images?.common, detail.images?.medium]
            for candidate in candidates {
                guard let trimmed = candidate?.trimmingCharacters(in: .whitespacesAndNewlines),
                      !trimmed.isEmpty,
                      let url = URL(string: trimmed) else {
                    continue
                }
                return url
            }
            return nil
        }()

        return HomePosterItem(
            id: detail.id,
            title: resolvedTitle,
            subtitle: subtitle,
            posterURL: posterURL,
            isNSFW: detail.nsfw
        )
    }

    func searchSubjects(
        keyword: String,
        sort: BangumiSearchSort = .match,
        dateFilter: SearchDateFilter? = nil,
        tags: [String] = [],
        nsfw: Bool? = false,
        limit: Int = 20,
        offset: Int = 0
    ) async throws -> SearchSubjectsPage {
        let normalized = Self.normalizeKeyword(keyword)
        let normalizedTags = Array(
            Set(
                tags.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                    .filter { !$0.isEmpty }
            )
        ).sorted()
        let apiTags: [String]? = normalizedTags.isEmpty ? nil : normalizedTags
        let airDates: [String]? = dateFilter?.airDateFilters

        guard !normalized.isEmpty || dateFilter != nil || apiTags != nil else {
            return SearchSubjectsPage(items: [], suggestions: [], total: 0, receivedCount: 0)
        }

        if offset == 0,
           dateFilter == nil,
           apiTags == nil,
           let bgmID = Self.exactBgmID(from: normalized) {
            async let exactDetailTask: SubjectDetailDTO? = try? await bgmRepository.getSubject(subjectID: bgmID)
            async let searchResultTask: Result<BangumiSearchSubjectsResponseDTO, Error> = {
                do {
                    return .success(
                        try await bgmRepository.searchSubjects(
                            keyword: normalized,
                            sort: sort,
                            types: [2],
                            tags: nil,
                            airDates: nil,
                            nsfw: nsfw,
                            limit: limit,
                            offset: offset
                        )
                    )
                } catch {
                    return .failure(error)
                }
            }()

            let (exactDetail, searchResult) = await (exactDetailTask, searchResultTask)

            if let exactDetail, !(nsfw == false && exactDetail.nsfw) {
                let pinnedItem = Self.makePosterItem(from: exactDetail)
                let response = try? searchResult.get()
                let searchSubjects = response?.data ?? []
                let mappedSearchItems = searchSubjects
                    .filter { $0.id != pinnedItem.id }
                    .map(Self.makePosterItem(from:))
                let combinedItems = [pinnedItem] + mappedSearchItems
                let suggestions = Self.extractSuggestions(
                    from: searchSubjects,
                    pinnedTitle: pinnedItem.title
                )

                return SearchSubjectsPage(
                    items: combinedItems,
                    suggestions: suggestions,
                    total: max(response?.total ?? 0, combinedItems.count),
                    receivedCount: searchSubjects.count
                )
            } else {
                let response = try searchResult.get()
                return SearchSubjectsPage(
                    items: response.data.map(Self.makePosterItem(from:)),
                    suggestions: Self.extractSuggestions(from: response.data),
                    total: response.total,
                    receivedCount: response.data.count
                )
            }
        }

        let response = try await bgmRepository.searchSubjects(
            keyword: normalized,
            sort: sort,
            types: [2],
            tags: apiTags,
            airDates: airDates,
            nsfw: nsfw,
            limit: limit,
            offset: offset
        )

        return SearchSubjectsPage(
            items: response.data.map(Self.makePosterItem(from:)),
            suggestions: (offset == 0 && !normalized.isEmpty) ? Self.extractSuggestions(from: response.data) : [],
            total: response.total,
            receivedCount: response.data.count
        )
    }
}
