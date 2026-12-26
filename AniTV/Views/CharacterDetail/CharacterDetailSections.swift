//
//  CharacterDetailSections.swift
//  AniTV
//
//  Created by Codex on 2026/12/26.
//

import SwiftUI
import Kingfisher

// MARK: - 顶部角色头部（头像 + 名称 + 简介）

struct CharacterHeaderView: View {
    let character: BgmCharacterDetailDTO
    let bioFocusBinding: FocusState<Bool>.Binding
    let onOpenFullBio: () -> Void
    var onMoveDown: (() -> Void)? = nil

    @State private var bioAvailableWidth: CGFloat = 820

    private static let portraitProcessor = DownsamplingImageProcessor(size: CGSize(width: 600, height: 600))

    private var isBioFocused: Bool {
        bioFocusBinding.wrappedValue
    }

    private var hasSummary: Bool {
        !character.summary.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private func bioAttributedString(for preview: CharacterBioPreview) -> AttributedString {
        var bodyAttr = AttributedString(preview.bodyText)
        bodyAttr.font = .system(size: 24, weight: .medium)
        bodyAttr.foregroundColor = .white.opacity(hasSummary ? 0.86 : 0.55)

        if !preview.suffixText.isEmpty {
            var suffixAttr = AttributedString(preview.suffixText)
            suffixAttr.font = .system(size: 24, weight: .semibold)
            suffixAttr.foregroundColor = .white.opacity(0.55)
            bodyAttr.append(suffixAttr)
        }
        return bodyAttr
    }

    var body: some View {
        let preview = CharacterDetailMetadataBuilder.formatBioPreview(
            summary: character.summary,
            maxWidth: bioAvailableWidth,
            fontSize: 24,
            maxLines: 4,
            moreText: "更多"
        )
        let bioContent = headerContent(preview: preview)

        if preview.isTruncated {
            bioContent
                .focusSection()
        } else {
            bioContent
        }
    }

    private func headerContent(preview: CharacterBioPreview) -> some View {
        HStack(alignment: .center, spacing: 56) {
            Color.white.opacity(0.10)
                .frame(width: 300, height: 300)
                .overlay(alignment: .top) {
                    KFImage(character.portraitURL)
                        .setProcessor(Self.portraitProcessor)
                        .cacheOriginalImage()
                        .cancelOnDisappear(true)
                        .placeholder {
                            ZStack {
                                Color.white.opacity(0.10)
                                Image(systemName: "person.fill")
                                    .font(.system(size: 80))
                                    .foregroundStyle(.white.opacity(0.35))
                            }
                            .frame(width: 300, height: 300)
                        }
                        .resizable()
                        .scaledToFill()
                        .frame(width: 300, height: 300, alignment: .top)
                }
                .clipShape(Circle())
                .shadow(color: .black.opacity(0.32), radius: 18, x: 0, y: 10)

            VStack(alignment: .leading, spacing: 20) {
                Text(character.displayName)
                    .font(.system(size: 56, weight: .bold))
                    .foregroundStyle(.primary)
                    .lineLimit(2)
                    .accessibilityIdentifier("character_header_title")

                if preview.isTruncated {
                    Button(action: onOpenFullBio) {
                        Text(bioAttributedString(for: preview))
                            .lineLimit(4)
                            .multilineTextAlignment(.leading)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .onGeometryChange(for: CGFloat.self) { proxy in
                                proxy.size.width
                            } action: { width in
                                if width > 120, abs(width - bioAvailableWidth) > 1 {
                                    bioAvailableWidth = width
                                }
                            }
                            .padding(20)
                            .frame(maxWidth: 860, alignment: .leading)
                            .background(
                                RoundedRectangle(cornerRadius: 18, style: .continuous)
                                    .fill(Color.white.opacity(isBioFocused ? 0.06 : 0))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 18, style: .continuous)
                                    .stroke(Color.white.opacity(isBioFocused ? 0.18 : 0), lineWidth: 1)
                            )
                            .animation(.easeInOut(duration: 0.18), value: isBioFocused)
                    }
                    .buttonStyle(CleanButtonStyle())
                    .focused(bioFocusBinding)
                    .onMoveCommand { direction in
                        if direction == .down {
                            onMoveDown?()
                        }
                    }
                    .accessibilityIdentifier("character_header_bio_button")
                    .padding(.leading, -20)
                } else {
                    Text(bioAttributedString(for: preview))
                        .lineLimit(4)
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .onGeometryChange(for: CGFloat.self) { proxy in
                            proxy.size.width
                        } action: { width in
                            if width > 120, abs(width - bioAvailableWidth) > 1 {
                                bioAvailableWidth = width
                            }
                        }
                        .frame(maxWidth: 860, alignment: .leading)
                        .accessibilityIdentifier("character_header_bio_text")
                }
            }
            .frame(maxWidth: 860, alignment: .leading)
        }
        .padding(.horizontal, 80)
        .padding(.top, 96)
        .padding(.bottom, 36)
        .frame(maxWidth: .infinity, alignment: .center)
    }
}

// MARK: - 出演动画卡片

struct CharacterAppearanceCardView: View {
    let item: CharacterAppearanceItem
    var isFocused: Bool = false
    var accessibilityID: String? = nil
    let onSelect: () -> Void

    private static let posterProcessor = DownsamplingImageProcessor(size: CGSize(width: 516, height: 732))

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Button(action: onSelect) {
                KFImage(item.posterURL)
                    .setProcessor(Self.posterProcessor)
                    .cacheOriginalImage()
                    .cancelOnDisappear(true)
                    .resizable()
                    .placeholder {
                        HomePosterLoadingSurface()
                    }
                    .fade(duration: 0.2)
                    .aspectRatio(contentMode: .fill)
                    .frame(width: 258, height: 366)
                    .clipped()
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .accessibilityHidden(true)
            }
            .buttonStyle(.card)
            .accessibilityLabel(item.displayTitle)
            .accessibilityValue(isFocused ? "focused" : "")
            .optionalCharacterAccessibilityID(accessibilityID)

            VStack(alignment: .leading, spacing: 4) {
                Text(item.displayTitle)
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)

                Text(item.castSubtitle.isEmpty ? " " : item.castSubtitle)
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .frame(width: 258, alignment: .leading)
            .offset(y: isFocused ? 20 : 0)
            .animation(.interactiveSpring(response: 0.35, dampingFraction: 0.82), value: isFocused)
        }
        .frame(width: 258, alignment: .leading)
    }
}

// MARK: - 角色吐槽卡片

struct CharacterCommentCardView: View {
    let comment: BgmCharacterCommentDTO
    var cardWidth: CGFloat = 466
    var cardHeight: CGFloat = 230
    var accessibilityID: String? = nil
    let action: () -> Void

    private static let avatarProcessor = DownsamplingImageProcessor(size: CGSize(width: 80, height: 80))

    private var dateText: String {
        AnimeDetailMetadataBuilder.formatCommentDate(comment.createdAt)
    }

    private var replyCount: Int {
        comment.visibleReplies.count
    }

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 12) {
                    KFImage(comment.user?.avatar?.preferredURL)
                        .setProcessor(Self.avatarProcessor)
                        .cacheOriginalImage()
                        .cancelOnDisappear(true)
                        .resizable()
                        .placeholder {
                            Image(systemName: "person.crop.circle.fill")
                                .resizable()
                                .foregroundStyle(.white.opacity(0.5))
                        }
                        .aspectRatio(contentMode: .fill)
                        .frame(width: 40, height: 40)
                        .clipShape(Circle())

                    VStack(alignment: .leading, spacing: 2) {
                        Text(comment.authorDisplayName)
                            .font(.system(size: 22, weight: .semibold))
                            .foregroundStyle(.white)
                            .lineLimit(1)

                        if !dateText.isEmpty {
                            Text(dateText)
                                .font(.system(size: 17))
                                .foregroundStyle(.white.opacity(0.55))
                        }
                    }

                    Spacer(minLength: 4)

                    if replyCount > 0 {
                        Text("\(replyCount) 回复")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.85))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(Capsule().fill(Color.white.opacity(0.14)))
                    }
                }

                Text(comment.content)
                    .font(.system(size: 19))
                    .foregroundStyle(.white.opacity(0.84))
                    .lineLimit(4)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)

                Spacer(minLength: 0)
            }
            .padding(20)
            .frame(width: cardWidth, height: cardHeight, alignment: .topLeading)
            .background(Color.white.opacity(0.11))
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(.card)
        .optionalCharacterAccessibilityID(accessibilityID)
        .frame(width: cardWidth)
    }
}

// MARK: - tvOS 长文本滚动阅读容器

private enum ReaderSheetFocus: Hashable {
    case content
    case closeButton
}

private struct ReaderScrollMetrics: Equatable {
    var offsetY: CGFloat = 0
    var maxOffsetY: CGFloat = 0
    var visibleHeight: CGFloat = 0
}

private struct CharacterScrollableReaderBox<Content: View>: View {
    let focusBinding: FocusState<ReaderSheetFocus?>.Binding
    let focusScope: Namespace.ID
    var showsFocusHighlight: Bool = true
    var onReachBottom: (() -> Void)? = nil
    @ViewBuilder let content: () -> Content

    @State private var scrollPosition = ScrollPosition(edge: .top)
    @State private var metrics = ReaderScrollMetrics()
    @State private var lastRequestedOffsetY: CGFloat = 0
    @State private var lastCommandDate: Date = .distantPast

    private var isFocused: Bool {
        focusBinding.wrappedValue == .content
    }

    var body: some View {
        ScrollView(.vertical, showsIndicators: true) {
            content()
                .padding(showsFocusHighlight ? 24 : 0)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollPosition($scrollPosition)
        .onScrollGeometryChange(for: ReaderScrollMetrics.self) { geometry in
            let offsetY = max(0, geometry.contentOffset.y + geometry.contentInsets.top)
            let maxOffsetY = max(
                0,
                geometry.contentSize.height - geometry.containerSize.height + geometry.contentInsets.top + geometry.contentInsets.bottom
            )
            return ReaderScrollMetrics(
                offsetY: offsetY,
                maxOffsetY: maxOffsetY,
                visibleHeight: geometry.containerSize.height
            )
        } action: { _, newMetrics in
            metrics = newMetrics
            if Date().timeIntervalSince(lastCommandDate) > 0.35 || abs(newMetrics.offsetY - lastRequestedOffsetY) < 2 {
                lastRequestedOffsetY = min(newMetrics.offsetY, newMetrics.maxOffsetY)
            }
        }
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(Color.white.opacity(showsFocusHighlight && isFocused ? 0.06 : 0))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(Color.white.opacity(showsFocusHighlight && isFocused ? 0.18 : 0), lineWidth: 1)
        )
        .focusable(true)
        .focusEffectDisabled(true)
        .focused(focusBinding, equals: .content)
        .prefersDefaultFocus(true, in: focusScope)
        .animation(.easeInOut(duration: 0.18), value: isFocused)
        .onMoveCommand { direction in
            let step = max(180, floor(metrics.visibleHeight * 0.45))
            let baseOffsetY = Date().timeIntervalSince(lastCommandDate) < 0.35
                ? lastRequestedOffsetY
                : metrics.offsetY
            let currentY = min(max(0, baseOffsetY), metrics.maxOffsetY)

            switch direction {
            case .down:
                if metrics.maxOffsetY > 4, currentY < metrics.maxOffsetY - 4 {
                    let nextY = min(metrics.maxOffsetY, currentY + step)
                    lastRequestedOffsetY = nextY
                    lastCommandDate = Date()
                    withAnimation(.easeOut(duration: 0.24)) {
                        scrollPosition.scrollTo(y: nextY)
                    }
                } else {
                    onReachBottom?()
                }
            case .up:
                if currentY > 4 {
                    let nextY = max(0, currentY - step)
                    lastRequestedOffsetY = nextY
                    lastCommandDate = Date()
                    withAnimation(.easeOut(duration: 0.24)) {
                        scrollPosition.scrollTo(y: nextY)
                    }
                }
            default:
                break
            }
        }
    }
}

// MARK: - 完整简介弹窗

struct CharacterBioSheetView: View {
    let character: BgmCharacterDetailDTO
    let onClose: () -> Void

    @FocusState private var focusedArea: ReaderSheetFocus?
    @Namespace private var sheetFocusScope

    private var summaryText: String {
        let trimmed = character.summary.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "暂无简介" : trimmed
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            VStack(alignment: .leading, spacing: 8) {
                Text(character.displayName)
                    .font(.title.bold())

                if !character.name.isEmpty && character.name != character.displayName {
                    Text(character.name)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            }

            CharacterScrollableReaderBox(
                focusBinding: $focusedArea,
                focusScope: sheetFocusScope,
                showsFocusHighlight: false,
                onReachBottom: nil
            ) {
                Text(summaryText)
                    .font(.body)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(60)
        .focusScope(sheetFocusScope)
        .onAppear {
            Task { @MainActor in
                await Task.yield()
                if focusedArea == nil {
                    focusedArea = .content
                }
            }
        }
        .onExitCommand {
            onClose()
        }
    }
}

// MARK: - 单条吐槽阅读弹窗

struct CharacterCommentReaderSheet: View {
    let comment: BgmCharacterCommentDTO
    let onClose: () -> Void

    @FocusState private var focusedArea: ReaderSheetFocus?
    @Namespace private var sheetFocusScope

    private var dateTimeText: String {
        AnimeDetailMetadataBuilder.formatCommentDateTime(comment.createdAt)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            HStack(spacing: 16) {
                KFImage(comment.user?.avatar?.preferredURL)
                    .resizable()
                    .placeholder {
                        Image(systemName: "person.crop.circle.fill")
                            .resizable()
                            .foregroundStyle(.white.opacity(0.5))
                    }
                    .aspectRatio(contentMode: .fill)
                    .frame(width: 56, height: 56)
                    .clipShape(Circle())

                VStack(alignment: .leading, spacing: 4) {
                    Text(comment.authorDisplayName)
                        .font(.title3.weight(.bold))

                    if !dateTimeText.isEmpty {
                        Text(dateTimeText)
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                }

                Spacer()
            }

            CharacterScrollableReaderBox(
                focusBinding: $focusedArea,
                focusScope: sheetFocusScope,
                onReachBottom: {
                    focusedArea = .closeButton
                }
            ) {
                VStack(alignment: .leading, spacing: 24) {
                    Text(comment.content)
                        .font(.body)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    let replies = comment.visibleReplies
                    if !replies.isEmpty {
                        VStack(alignment: .leading, spacing: 16) {
                            Text("回复（\(replies.count)）")
                                .font(.headline)
                                .foregroundStyle(.secondary)

                            ForEach(replies) { reply in
                                HStack(alignment: .top, spacing: 14) {
                                    KFImage(reply.user?.avatar?.preferredURL)
                                        .resizable()
                                        .placeholder {
                                            Image(systemName: "person.crop.circle.fill")
                                                .resizable()
                                                .foregroundStyle(.white.opacity(0.45))
                                        }
                                        .aspectRatio(contentMode: .fill)
                                        .frame(width: 40, height: 40)
                                        .clipShape(Circle())

                                    VStack(alignment: .leading, spacing: 6) {
                                        HStack(spacing: 10) {
                                            Text(reply.authorDisplayName)
                                                .font(.callout.weight(.semibold))
                                                .foregroundStyle(.primary)

                                            let replyDate = AnimeDetailMetadataBuilder.formatCommentDateTime(reply.createdAt)
                                            if !replyDate.isEmpty {
                                                Text(replyDate)
                                                    .font(.caption)
                                                    .foregroundStyle(.secondary)
                                            }
                                        }

                                        Text(reply.content)
                                            .font(.callout)
                                            .foregroundStyle(.primary.opacity(0.9))
                                            .fixedSize(horizontal: false, vertical: true)
                                    }
                                }
                                .padding(16)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(
                                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                                        .fill(Color.white.opacity(0.08))
                                )
                            }
                        }
                    }
                }
            }

            HStack {
                Spacer()
                Button("关闭", action: onClose)
                    .buttonStyle(.borderedProminent)
                    .focused($focusedArea, equals: .closeButton)
                    .onMoveCommand { direction in
                        if direction == .up {
                            focusedArea = .content
                        }
                    }
                Spacer()
            }
        }
        .padding(60)
        .focusScope(sheetFocusScope)
        .onAppear {
            Task { @MainActor in
                await Task.yield()
                if focusedArea == nil {
                    focusedArea = .content
                }
            }
        }
        .onExitCommand {
            onClose()
        }
    }
}

// MARK: - 全部角色吐槽弹窗

struct CharacterAllCommentsSheet: View {
    let comments: [BgmCharacterCommentDTO]
    let totalCount: Int
    let onClose: () -> Void

    @FocusState private var focusedCommentID: Int?
    @Namespace private var sheetFocusNamespace

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 14) {
                Text("角色吐槽")
                    .font(.system(size: 38, weight: .bold))
                    .foregroundStyle(.white)

                if totalCount > 0 {
                    Text("\(totalCount)条")
                        .font(.system(size: 22, weight: .medium))
                        .foregroundStyle(.white.opacity(0.56))
                }
            }
            .padding(.horizontal, 52)
            .padding(.top, 42)
            .padding(.bottom, 26)

            Color.white.opacity(0.12)
                .frame(height: 1)
                .padding(.horizontal, 40)

            ScrollView(.vertical, showsIndicators: true) {
                LazyVStack(spacing: 0) {
                    ForEach(Array(comments.enumerated()), id: \.element.id) { index, item in
                        CharacterAllCommentRowView(
                            comment: item,
                            isFocused: focusedCommentID == item.id
                        )
                        .focusable(true)
                        .focused($focusedCommentID, equals: item.id)
                        .prefersDefaultFocus(index == 0, in: sheetFocusNamespace)
                        .accessibilityIdentifier("character_all_comments_row_\(index)")

                        if index < comments.count - 1 {
                            Color.white.opacity(0.10)
                                .frame(height: 1)
                                .padding(.leading, 102)
                                .padding(.trailing, 32)
                        }
                    }

                    if !comments.isEmpty {
                        Text("已显示全部可加载评论")
                            .font(.system(size: 19, weight: .medium))
                            .foregroundStyle(.white.opacity(0.45))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 30)
                    }
                }
                .padding(.horizontal, 34)
                .padding(.vertical, 20)
            }
        }
        .frame(width: 1760, height: 1000, alignment: .topLeading)
        .accessibilityIdentifier("character_all_comments_sheet")
        .focusScope(sheetFocusNamespace)
        .onAppear {
            Task { @MainActor in
                await Task.yield()
                if focusedCommentID == nil {
                    focusedCommentID = comments.first?.id
                }
            }
        }
        .onExitCommand {
            onClose()
        }
    }
}

private struct CharacterAllCommentRowView: View {
    let comment: BgmCharacterCommentDTO
    let isFocused: Bool

    private static let avatarProcessor = DownsamplingImageProcessor(size: CGSize(width: 112, height: 112))

    private var dateTimeText: String {
        AnimeDetailMetadataBuilder.formatCommentDateTime(comment.createdAt)
    }

    var body: some View {
        HStack(alignment: .top, spacing: 20) {
            KFImage(comment.user?.avatar?.preferredURL)
                .setProcessor(Self.avatarProcessor)
                .cacheOriginalImage()
                .cancelOnDisappear(true)
                .resizable()
                .placeholder {
                    Image(systemName: "person.crop.circle.fill")
                        .resizable()
                        .foregroundStyle(.white.opacity(0.5))
                }
                .aspectRatio(contentMode: .fill)
                .frame(width: 56, height: 56)
                .clipShape(Circle())

            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .center, spacing: 12) {
                    Text(comment.authorDisplayName)
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.76))
                        .lineLimit(1)

                    Spacer(minLength: 16)

                    if !dateTimeText.isEmpty {
                        Text(dateTimeText)
                            .font(.system(size: 18, weight: .medium))
                            .foregroundStyle(.white.opacity(0.46))
                    }
                }

                Text(comment.content)
                    .font(.system(size: 25, weight: .regular))
                    .foregroundStyle(.white.opacity(0.95))
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)

                let replies = comment.visibleReplies
                if !replies.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(replies) { reply in
                            HStack(alignment: .top, spacing: 8) {
                                Text("\(reply.authorDisplayName)：")
                                    .font(.system(size: 19, weight: .semibold))
                                    .foregroundStyle(.white.opacity(0.72))

                                Text(reply.content)
                                    .font(.system(size: 19, weight: .regular))
                                    .foregroundStyle(.white.opacity(0.78))
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(Color.white.opacity(0.06))
                    )
                    .padding(.top, 4)
                }
            }
        }
        .padding(.horizontal, 26)
        .padding(.vertical, 24)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(Color.white.opacity(isFocused ? 0.12 : 0))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(Color.white.opacity(isFocused ? 0.28 : 0), lineWidth: 1.5)
        )
        .animation(.easeInOut(duration: 0.16), value: isFocused)
    }
}

// MARK: - 底部深色信息区

struct CharacterFooterInfoView: View {
    let leftItems: [DetailInfoRowItem]
    let rightItems: [DetailInfoRowItem]
    let footerFocusBinding: FocusState<Bool>.Binding
    var availableWidth: CGFloat = 1800

    private var isFocused: Bool {
        footerFocusBinding.wrappedValue
    }

    private var infoBlockWidth: CGFloat {
        floor(max(600, availableWidth) * 2 / 3)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 26) {
                Text("信息")
                    .font(.system(size: 34, weight: .bold))
                    .foregroundStyle(.white)

                HStack(alignment: .top, spacing: 60) {
                    if !leftItems.isEmpty {
                        infoColumn(rows: leftItems)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }

                    if !rightItems.isEmpty {
                        infoColumn(rows: rightItems)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
            .padding(20)
            .frame(width: infoBlockWidth, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(Color.white.opacity(isFocused ? 0.06 : 0))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(Color.white.opacity(isFocused ? 0.18 : 0), lineWidth: 1)
            )
            .focusable(true)
            .focused(footerFocusBinding)
            .animation(.easeInOut(duration: 0.18), value: isFocused)
        }
        .padding(.horizontal, 60)
        .padding(.top, 52)
        .padding(.bottom, 84)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(red: 0.04, green: 0.04, blue: 0.05).opacity(0.72))
        .overlay(alignment: .top) {
            Color.white.opacity(0.08)
                .frame(height: 1)
        }
        .focusSection()
    }

    private func infoColumn(rows: [DetailInfoRowItem]) -> some View {
        VStack(alignment: .leading, spacing: 22) {
            ForEach(rows) { row in
                VStack(alignment: .leading, spacing: 4) {
                    Text(row.title)
                        .font(.system(size: 19, weight: .medium))
                        .foregroundStyle(.white.opacity(0.5))

                    Text(row.value)
                        .font(.system(size: 20, weight: .medium))
                        .foregroundStyle(.white.opacity(0.92))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
}

private extension View {
    @ViewBuilder
    func optionalCharacterAccessibilityID(_ identifier: String?) -> some View {
        if let identifier {
            self.accessibilityIdentifier(identifier)
        } else {
            self
        }
    }
}
