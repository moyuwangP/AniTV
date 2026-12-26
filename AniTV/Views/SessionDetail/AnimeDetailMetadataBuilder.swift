//
//  AnimeDetailMetadataBuilder.swift
//  AniTV
//
//  Created by Codex on 2026/12/01.
//

import CoreGraphics
import Foundation

nonisolated struct DetailInfoRowItem: Equatable, Hashable, Identifiable, Sendable {
    let id: String
    let title: String
    let value: String
}

nonisolated struct DetailTagGroupItem: Equatable, Identifiable, Sendable {
    let id: String
    let title: String
    let value: String
}

nonisolated struct DetailCommentsShelfLayout: Sendable {
    let displayedComments: [BgmSubjectCommentDTO]
    let showsAllCommentsCard: Bool
    let commentCardWidth: CGFloat
    let allCommentsCardWidth: CGFloat
}

nonisolated enum AnimeDetailMetadataBuilder {
    private static let regionTags: Set<String> = Set(
        SearchTagGroup.region.tags + ["中国香港", "中国台湾"]
    )
    private static let genreTags: Set<String> = Set(SearchTagGroup.genre.tags)
    private static let sourceTags: Set<String> = Set(SearchTagGroup.source.tags)
    private static let settingTags: Set<String> = Set(SearchTagGroup.setting.tags)
    private static let emotionTags: Set<String> = Set(SearchTagGroup.emotion.tags)
    private static let categoryTags: Set<String> = Set(SearchTagGroup.category.tags)

    private static let staffCreditPrefixes = [
        "脚本：", "脚本:",
        "コンテ", "絵コンテ",
        "演出：", "演出:",
        "作画監督", "総作画監督", "作画监督", "总作画监督",
        "分镜：", "分镜:", "分鏡：", "分鏡:"
    ]

    /// 根据 TMDB Logo 纵横比计算自适应展示尺寸，确保横版与竖版 Logo 均从左上角充分展示。
    static func logoBoxSize(for aspectRatio: Double) -> CGSize {
        guard aspectRatio.isFinite, aspectRatio > 0 else {
            return CGSize(width: 560, height: 220)
        }

        let maxW: Double
        let maxH: Double
        if aspectRatio >= 1.5 {
            maxW = 680
            maxH = 220
        } else if aspectRatio >= 0.85 {
            maxW = 440
            maxH = 340
        } else {
            maxW = 340
            maxH = 400
        }

        if maxW / aspectRatio <= maxH {
            return CGSize(width: maxW, height: maxW / aspectRatio)
        } else {
            return CGSize(width: maxH * aspectRatio, height: maxH)
        }
    }

    /// 组装首屏分类与类型副标题：`节目分类 · 节目类型1 · 节目类型2`
    static func heroCategoryAndGenresText(subject: SubjectDetailDTO?) -> String {
        guard let subject else { return "" }

        var parts: [String] = []
        if let platform = subject.platform?.trimmingCharacters(in: .whitespacesAndNewlines),
           !platform.isEmpty {
            parts.append(platform)
        } else {
            switch subject.type {
            case 2:
                parts.append("TV")
            case 6:
                parts.append("LIVE")
            default:
                break
            }
        }

        let matchedGenres = matchedOrderedTags(from: subject, allowedSet: genreTags)
        parts.append(contentsOf: matchedGenres.prefix(2))
        return parts.joined(separator: " · ")
    }

    /// 是否展示详情页「剧集列表」栏目（仅 1 集的条目不展示）。
    static func shouldDisplayEpisodesSection(
        subject: SubjectDetailDTO?,
        episodes: [BgmEpisodeInfo],
        isEpisodesLoading: Bool
    ) -> Bool {
        if episodes.count == 1 {
            return false
        }
        if isEpisodesLoading && episodes.isEmpty {
            let declaredCount = subject?.totalEpisodes ?? subject?.eps ?? 0
            if declaredCount == 1 {
                return false
            }
        }
        return isEpisodesLoading || !episodes.isEmpty
    }

    /// 当存在最近 7 天内已播出的正片集数时，展示「新剧集」徽章。
    static func hasNewEpisodeBadge(
        episodes: [BgmEpisodeInfo],
        referenceDate: Date = Date(),
        calendar: Calendar = .current
    ) -> Bool {
        let endOfToday = calendar.date(
            byAdding: .day,
            value: 1,
            to: calendar.startOfDay(for: referenceDate)
        ) ?? referenceDate
        guard let sevenDaysAgo = calendar.date(
            byAdding: .day,
            value: -7,
            to: calendar.startOfDay(for: referenceDate)
        ) else {
            return false
        }

        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = "yyyy-MM-dd"

        let hasMainEpisodes = episodes.contains { $0.type == 0 }
        for episode in episodes {
            if hasMainEpisodes, episode.type != 0 {
                continue
            }
            let rawDate = episode.airdate.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !rawDate.isEmpty, let airDate = formatter.date(from: rawDate) else {
                continue
            }
            if airDate >= sevenDaysAgo && airDate < endOfToday {
                return true
            }
        }
        return false
    }

    /// 将 `yyyy-MM-dd` 格式化为 `YYYY 年 MM 月 DD 日`
    static func formatEpisodeAirdate(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }
        let parts = trimmed.split(separator: "-")
        guard parts.count == 3,
              let year = Int(parts[0]),
              let month = Int(parts[1]),
              let day = Int(parts[2]),
              (1...12).contains(month),
              (1...31).contains(day) else {
            return ""
        }
        return String(format: "%04d 年 %02d 月 %02d 日", year, month, day)
    }

    /// 清理分集简介中的换行与末尾制作人员表段落，确保有限行数优先展示正文。
    static func cleanedEpisodeSynopsis(_ raw: String) -> String {
        let normalized = raw
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalized.isEmpty else { return "" }

        var paragraphs = normalized
            .components(separatedBy: "\n\n")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        while let last = paragraphs.last, isStaffCreditParagraph(last) {
            paragraphs.removeLast()
        }

        let source = paragraphs.isEmpty ? [normalized] : paragraphs
        return source
            .joined(separator: " ")
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }

    /// 生成底部左栏「信息」条目
    static func buildInfoItems(subject: SubjectDetailDTO?, episodesCount: Int) -> [DetailInfoRowItem] {
        guard let subject else { return [] }
        var items: [DetailInfoRowItem] = []

        if let yearText = extractYearText(from: subject.date) {
            items.append(DetailInfoRowItem(id: "releaseDate", title: "发行时间", value: yearText))
        }

        let resolvedEpisodeCount = subject.totalEpisodes ?? subject.eps ?? episodesCount
        if resolvedEpisodeCount > 0 {
            items.append(DetailInfoRowItem(id: "episodes", title: "集数", value: "\(resolvedEpisodeCount)集"))
        }

        let regions = matchedOrderedTags(from: subject, allowedSet: regionTags)
        if !regions.isEmpty {
            items.append(DetailInfoRowItem(id: "region", title: "出品地区", value: regions.joined(separator: "、")))
        }

        if let studio = infoboxValue(in: subject.infobox, matchingKeys: ["动画制作", "制作"]) {
            items.append(DetailInfoRowItem(id: "studio", title: "动画制作", value: studio))
        }

        if let copyright = infoboxValue(in: subject.infobox, matchingKeys: ["Copyright", "版权"], caseInsensitive: true) {
            items.append(DetailInfoRowItem(id: "copyright", title: "Copyright", value: copyright))
        }

        return items
    }

    /// 生成底部右栏「标签」分组（为空的分组自动省略）
    static func buildTagGroups(subject: SubjectDetailDTO?) -> [DetailTagGroupItem] {
        guard let subject else { return [] }
        var groups: [DetailTagGroupItem] = []
        var excludedNames = Set<String>()

        let genres = matchedOrderedTags(from: subject, allowedSet: genreTags)
        if !genres.isEmpty {
            groups.append(DetailTagGroupItem(id: "genre", title: "类型", value: genres.joined(separator: "、")))
            genres.forEach { excludedNames.insert($0.lowercased()) }
        }

        let sources = matchedOrderedTags(from: subject, allowedSet: sourceTags)
        if !sources.isEmpty {
            groups.append(DetailTagGroupItem(id: "source", title: "来源", value: sources.joined(separator: "、")))
            sources.forEach { excludedNames.insert($0.lowercased()) }
        }

        let settings = matchedOrderedTags(from: subject, allowedSet: settingTags)
        if !settings.isEmpty {
            groups.append(DetailTagGroupItem(id: "setting", title: "设定", value: settings.joined(separator: "、")))
            settings.forEach { excludedNames.insert($0.lowercased()) }
        }

        let emotions = matchedOrderedTags(from: subject, allowedSet: emotionTags)
        if !emotions.isEmpty {
            groups.append(DetailTagGroupItem(id: "emotion", title: "情绪", value: emotions.joined(separator: "、")))
            emotions.forEach { excludedNames.insert($0.lowercased()) }
        }

        // 额外剔除地区、分类/平台、动画制作公司与纯年份标签
        regionTags.forEach { excludedNames.insert($0.lowercased()) }
        categoryTags.forEach { excludedNames.insert($0.lowercased()) }
        if let platform = subject.platform?.trimmingCharacters(in: .whitespacesAndNewlines), !platform.isEmpty {
            excludedNames.insert(platform.lowercased())
        }
        if let studio = infoboxValue(in: subject.infobox, matchingKeys: ["动画制作", "制作"]) {
            excludedNames.insert(studio.lowercased())
            for part in studio.components(separatedBy: CharacterSet(charactersIn: "、,/／")) {
                let trimmed = part.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty {
                    excludedNames.insert(trimmed.lowercased())
                }
            }
        }

        let sortedTags = (subject.tags ?? []).sorted { lhs, rhs in
            if lhs.count != rhs.count {
                return lhs.count > rhs.count
            }
            return lhs.name < rhs.name
        }

        var otherTags: [String] = []
        var seenOther = Set<String>()
        for tag in sortedTags {
            let trimmed = tag.name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }
            let lowered = trimmed.lowercased()
            guard !excludedNames.contains(lowered),
                  !isYearOrMonthTag(trimmed),
                  seenOther.insert(lowered).inserted else {
                continue
            }
            otherTags.append(trimmed)
            if otherTags.count >= 5 {
                break
            }
        }

        if !otherTags.isEmpty {
            groups.append(DetailTagGroupItem(id: "other", title: "其他", value: otherTags.joined(separator: "、")))
        }

        return groups
    }

    /// 去重整理关联条目：动画条目（type == 2）优先展示，非动画条目紧随其后并保持原序。
    static func prepareRelatedSubjects(_ items: [BgmRelatedSubjectDTO]) -> [BgmRelatedSubjectDTO] {
        var seen = Set<Int>()
        let uniqueItems = items.filter { seen.insert($0.id).inserted }
        let animeItems = uniqueItems.filter { $0.type == 2 }
        let otherItems = uniqueItems.filter { $0.type != 2 }
        return animeItems + otherItems
    }

    /// 判断横向滑动列表是否需要触发下一页预加载。
    static func shouldTriggerHorizontalPagination(
        currentIndex: Int,
        totalLoadedCount: Int,
        hasMore: Bool,
        isLoadingMore: Bool,
        prefetchThreshold: Int = 5
    ) -> Bool {
        guard hasMore, !isLoadingMore, totalLoadedCount > 0 else { return false }
        let thresholdIndex = max(0, totalLoadedCount - max(1, prefetchThreshold))
        return currentIndex >= thresholdIndex
    }

    /// 计算「番剧吐槽」固定 4 卡槽位布局（最多 3 条吐槽 + 1 张方形“所有评论”卡）
    static func buildCommentsShelfLayout(
        comments: [BgmSubjectCommentDTO],
        totalCount: Int,
        availableWidth: CGFloat,
        cardHeight: CGFloat = 230,
        spacing: CGFloat = 44
    ) -> DetailCommentsShelfLayout {
        let displayed = Array(comments.prefix(3))
        let showsAll = totalCount >= 4 || comments.count >= 4
        let allWidth = cardHeight
        let resolvedWidth = max(960, availableWidth)
        let cardWidth = floor((resolvedWidth - allWidth - spacing * 3) / 3)
        return DetailCommentsShelfLayout(
            displayedComments: displayed,
            showsAllCommentsCard: showsAll,
            commentCardWidth: cardWidth,
            allCommentsCardWidth: allWidth
        )
    }

    static func formatCommentDate(_ timestamp: Int, timeZone: TimeZone = .current) -> String {
        guard timestamp > 0 else { return "" }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let date = Date(timeIntervalSince1970: TimeInterval(timestamp))
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        guard let year = parts.year, let month = parts.month, let day = parts.day else {
            return ""
        }
        return String(format: "%04d-%02d-%02d", year, month, day)
    }

    static func formatCommentDateTime(_ timestamp: Int, timeZone: TimeZone = .current) -> String {
        guard timestamp > 0 else { return "" }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let date = Date(timeIntervalSince1970: TimeInterval(timestamp))
        let parts = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        guard let year = parts.year,
              let month = parts.month,
              let day = parts.day,
              let hour = parts.hour,
              let minute = parts.minute else {
            return ""
        }
        return String(format: "%04d-%02d-%02d %02d:%02d", year, month, day, hour, minute)
    }

    // MARK: - Private Helpers

    private static func orderedUniqueCandidateTagNames(from subject: SubjectDetailDTO) -> [String] {
        var result: [String] = []
        var seen = Set<String>()

        for name in subject.metaTags ?? [] {
            let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, seen.insert(trimmed).inserted else { continue }
            result.append(trimmed)
        }

        let sortedTags = (subject.tags ?? []).sorted { lhs, rhs in
            if lhs.count != rhs.count {
                return lhs.count > rhs.count
            }
            return lhs.name < rhs.name
        }
        for tag in sortedTags {
            let trimmed = tag.name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, seen.insert(trimmed).inserted else { continue }
            result.append(trimmed)
        }

        return result
    }

    private static func matchedOrderedTags(
        from subject: SubjectDetailDTO,
        allowedSet: Set<String>
    ) -> [String] {
        orderedUniqueCandidateTagNames(from: subject).filter { allowedSet.contains($0) }
    }

    private static func infoboxValue(
        in infobox: [SubjectInfoboxItemDTO]?,
        matchingKeys keys: [String],
        caseInsensitive: Bool = false
    ) -> String? {
        guard let infobox else { return nil }
        for targetKey in keys {
            for entry in infobox {
                let entryKey = entry.key.trimmingCharacters(in: .whitespacesAndNewlines)
                let matched = caseInsensitive
                    ? entryKey.caseInsensitiveCompare(targetKey) == .orderedSame
                    : entryKey == targetKey
                if matched {
                    let text = entry.displayText
                    if !text.isEmpty {
                        return text
                    }
                }
            }
        }
        return nil
    }

    private static func extractYearText(from dateString: String?) -> String? {
        guard let raw = dateString?.trimmingCharacters(in: .whitespacesAndNewlines),
              raw.count >= 4 else {
            return nil
        }
        let prefix = String(raw.prefix(4))
        guard Int(prefix) != nil else { return nil }
        return "\(prefix) 年"
    }

    private static func isYearOrMonthTag(_ value: String) -> Bool {
        let pattern = #"^\d{4}(年(\d{1,2}月)?)?$"#
        return value.range(of: pattern, options: .regularExpression) != nil
    }

    private static func isStaffCreditParagraph(_ paragraph: String) -> Bool {
        let lines = paragraph
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        guard !lines.isEmpty else { return false }

        let matchingCount = lines.filter { line in
            staffCreditPrefixes.contains { prefix in
                line.hasPrefix(prefix)
            }
        }.count
        return matchingCount > 0 && matchingCount * 2 >= lines.count
    }
}
