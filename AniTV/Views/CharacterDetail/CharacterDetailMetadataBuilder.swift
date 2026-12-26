//
//  CharacterDetailMetadataBuilder.swift
//  AniTV
//
//  Created by Codex on 2026/12/26.
//

import CoreGraphics
import Foundation
import UIKit

nonisolated enum CharacterAppearanceRole: Int, CaseIterable, Hashable, Sendable {
    case main = 1
    case supporting = 2
    case cameo = 3

    var title: String {
        switch self {
        case .main:
            return "主角"
        case .supporting:
            return "配角"
        case .cameo:
            return "客串"
        }
    }
}

nonisolated struct CharacterAppearanceItem: Identifiable, Equatable, Sendable {
    let role: CharacterAppearanceRole
    let subjectID: Int
    let displayTitle: String
    let posterURL: URL?
    let castSubtitle: String

    var id: String {
        "\(role.rawValue)-\(subjectID)"
    }
}

nonisolated struct CharacterAppearanceSection: Identifiable, Equatable, Sendable {
    let role: CharacterAppearanceRole
    let items: [CharacterAppearanceItem]

    var id: Int { role.rawValue }
    var title: String { role.title }
}

nonisolated struct CharacterCommentsShelfLayout: Sendable {
    let displayedComments: [BgmCharacterCommentDTO]
    let showsAllCommentsCard: Bool
    let commentCardWidth: CGFloat
    let allCommentsCardWidth: CGFloat
}

nonisolated struct CharacterBioPreview: Equatable, Sendable {
    let bodyText: String
    let suffixText: String
    let isTruncated: Bool
}

nonisolated enum CharacterDetailMetadataBuilder {
    private static let unknownRelationSortPriority = Int.max

    /// 按 `CharacterCastType` 映射顺序（0 → 1 → 2 → 3 → 4 → 5 → 6）选取优先级最高的第一人。
    static func formatCastSubtitle(_ casts: [BgmCharacterCastDTO]) -> String {
        var bestCast: (priority: Int, label: String, name: String)? = nil

        for cast in casts {
            let name = cast.person.displayName
            guard !name.isEmpty else { continue }

            let castType = cast.castType
            let priority = castType?.sortPriority ?? unknownRelationSortPriority
            let label = castType?.displayLabel ?? "配音"

            if let current = bestCast {
                // 仅当优先级严格更高时替换，保证同优先级保持原数组顺序取第一人
                if priority < current.priority {
                    bestCast = (priority, label, name)
                }
            } else {
                bestCast = (priority, label, name)
            }
        }

        guard let bestCast else { return "" }
        return "\(bestCast.label) \(bestCast.name)"
    }

    /// 严格过滤 `subject.type == 2`（动画），按 `type` 拆分为 主角(1) / 配角(2) / 客串(3)，组内按 `subject.id` 去重并隐藏空分组。
    static func prepareAppearanceSections(from items: [BgmCharacterSubjectDTO]) -> [CharacterAppearanceSection] {
        let animeItems = items.filter { $0.subject.type == 2 }
        var sections: [CharacterAppearanceSection] = []

        for role in CharacterAppearanceRole.allCases {
            var seenSubjectIDs = Set<Int>()
            var roleItems: [CharacterAppearanceItem] = []

            for item in animeItems where item.type == role.rawValue {
                guard seenSubjectIDs.insert(item.subject.id).inserted else { continue }
                roleItems.append(
                    CharacterAppearanceItem(
                        role: role,
                        subjectID: item.subject.id,
                        displayTitle: item.subject.displayTitle,
                        posterURL: item.subject.posterURL,
                        castSubtitle: formatCastSubtitle(item.casts)
                    )
                )
            }

            if !roleItems.isEmpty {
                sections.append(CharacterAppearanceSection(role: role, items: roleItems))
            }
        }

        return sections
    }

    /// 过滤 `简体中文名` 与空值项，按索引偶/奇分配为左右两列。
    static func buildInfoboxColumns(
        from infobox: [BgmCharacterInfoboxItemDTO]
    ) -> (left: [DetailInfoRowItem], right: [DetailInfoRowItem]) {
        var left: [DetailInfoRowItem] = []
        var right: [DetailInfoRowItem] = []
        var keptIndex = 0

        for entry in infobox {
            let key = entry.key.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !key.isEmpty, key != "简体中文名" else { continue }
            let value = entry.displayText
            guard !value.isEmpty else { continue }

            let row = DetailInfoRowItem(
                id: "\(keptIndex)-\(key)",
                title: key,
                value: value
            )
            if keptIndex % 2 == 0 {
                left.append(row)
            } else {
                right.append(row)
            }
            keptIndex += 1
        }

        return (left, right)
    }

    /// 按 `character.id-relation.id` 去重并保持原序。
    static func prepareRelations(_ relations: [BgmCharacterRelationDTO]) -> [BgmCharacterRelationDTO] {
        var seen = Set<String>()
        return relations.filter { seen.insert($0.uniqueKey).inserted }
    }

    /// 过滤 `state != 0` 与空白内容，按 `createdAt` 降序排列（同时间戳按 `id` 降序）。
    static func prepareComments(_ comments: [BgmCharacterCommentDTO]) -> [BgmCharacterCommentDTO] {
        comments
            .filter {
                $0.state == 0 && !$0.content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            }
            .sorted { lhs, rhs in
                if lhs.createdAt != rhs.createdAt {
                    return lhs.createdAt > rhs.createdAt
                }
                return lhs.id > rhs.id
            }
    }

    /// 计算「角色吐槽」固定 4 卡槽位布局（最多 3 条吐槽 + 1 张方形“所有评论”卡）。
    static func buildCommentsShelfLayout(
        comments: [BgmCharacterCommentDTO],
        totalCount: Int,
        availableWidth: CGFloat,
        cardHeight: CGFloat = 230,
        spacing: CGFloat = 44
    ) -> CharacterCommentsShelfLayout {
        let displayed = Array(comments.prefix(3))
        let showsAll = totalCount >= 4 || comments.count >= 4
        let allWidth = cardHeight
        let resolvedWidth = max(960, availableWidth)
        let cardWidth = floor((resolvedWidth - allWidth - spacing * 3) / 3)
        return CharacterCommentsShelfLayout(
            displayedComments: displayed,
            showsAllCommentsCard: showsAll,
            commentCardWidth: cardWidth,
            allCommentsCardWidth: allWidth
        )
    }

    /// 格式化角色简介预览，确保“更多”文案始终紧跟在最终行末尾。
    static func formatBioPreview(
        summary: String,
        maxWidth: CGFloat,
        fontSize: CGFloat = 24,
        maxLines: Int = 4,
        moreText: String = "更多"
    ) -> CharacterBioPreview {
        let normalized = summary
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        guard !normalized.isEmpty else {
            return CharacterBioPreview(bodyText: "暂无简介", suffixText: "", isTruncated: false)
        }

        let effectiveWidth = max(120, maxWidth - 8)
        let font = UIFont.systemFont(ofSize: fontSize, weight: .medium)

        if countLines(of: normalized, font: font, maxWidth: effectiveWidth) <= maxLines {
            return CharacterBioPreview(bodyText: normalized, suffixText: "", isTruncated: false)
        }

        let chars = Array(normalized)
        var low = 0
        var high = chars.count
        var bestPrefix = ""

        while low <= high {
            let mid = (low + high) / 2
            let prefix = String(chars[0..<mid]).trimmingCharacters(in: .whitespacesAndNewlines)
            let candidate = "\(prefix)...\(moreText)"
            if countLines(of: candidate, font: font, maxWidth: effectiveWidth) <= maxLines {
                bestPrefix = prefix
                low = mid + 1
            } else {
                high = mid - 1
            }
        }

        return CharacterBioPreview(bodyText: "\(bestPrefix)...", suffixText: moreText, isTruncated: true)
    }

    private static func countLines(of text: String, font: UIFont, maxWidth: CGFloat) -> Int {
        guard !text.isEmpty else { return 0 }
        let textStorage = NSTextStorage(
            string: text,
            attributes: [.font: font]
        )
        let textContainer = NSTextContainer(size: CGSize(width: maxWidth, height: .greatestFiniteMagnitude))
        textContainer.lineFragmentPadding = 0
        textContainer.maximumNumberOfLines = 0
        textContainer.lineBreakMode = .byWordWrapping

        let layoutManager = NSLayoutManager()
        layoutManager.addTextContainer(textContainer)
        textStorage.addLayoutManager(layoutManager)

        var lineCount = 0
        var index = 0
        let numberOfGlyphs = layoutManager.numberOfGlyphs
        var lineRange = NSRange(location: 0, length: 0)

        while index < numberOfGlyphs {
            layoutManager.lineFragmentRect(forGlyphAt: index, effectiveRange: &lineRange)
            index = NSMaxRange(lineRange)
            lineCount += 1
        }

        return max(1, lineCount)
    }

    /// 计算横向栏目末尾需要补齐的不可见聚焦引导宽度（仅在内容总宽小于视口可用宽度时 > 0）。
    static func trailingFocusGuideWidth(
        itemCount: Int,
        itemWidth: CGFloat,
        spacing: CGFloat,
        availableWidth: CGFloat
    ) -> CGFloat {
        guard itemCount > 0, availableWidth > 0 else { return 0 }
        let contentWidth = CGFloat(itemCount) * itemWidth + CGFloat(max(0, itemCount - 1)) * spacing
        return max(0, floor(availableWidth - contentWidth))
    }
}
