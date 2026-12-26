//
//  AnimeDetailSections.swift
//  AniTV
//
//  Created by Codex on 2026/12/01.
//

import SwiftUI
import Kingfisher

// MARK: - 关联条目卡片

struct DetailRelatedSubjectCardView: View {
    let item: BgmRelatedSubjectDTO
    var isFocused: Bool = false
    var accessibilityID: String? = nil
    var onMoveUp: (() -> Void)? = nil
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
            .optionalAccessibilityIdentifier(accessibilityID)
            .onMoveCommand { direction in
                if direction == .up {
                    onMoveUp?()
                }
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(item.relation.isEmpty ? "关联" : item.relation)
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(.white.opacity(0.62))
                    .lineLimit(1)

                Text(item.displayTitle)
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
            }
            .frame(width: 258, alignment: .leading)
            .offset(y: isFocused ? 20 : 0)
            .animation(.interactiveSpring(response: 0.35, dampingFraction: 0.82), value: isFocused)
        }
        .frame(width: 258, alignment: .leading)
    }
}

// MARK: - 圆形角色与制作人员卡片

struct DetailCircularPersonCardView: View {
    let imageURL: URL?
    let primaryText: String
    let secondaryText: String?
    var isFocused: Bool = false
    var isSpoiler: Bool = false
    var action: () -> Void = {}

    private static let avatarProcessor = DownsamplingImageProcessor(size: CGSize(width: 448, height: 448))

    var body: some View {
        VStack(alignment: .center, spacing: 16) {
            Button(action: action) {
                Color.white.opacity(0.10)
                    .frame(width: 224, height: 224)
                    .overlay(alignment: .top) {
                        KFImage(imageURL)
                            .setProcessor(Self.avatarProcessor)
                            .cacheOriginalImage()
                            .cancelOnDisappear(true)
                            .placeholder {
                                ZStack {
                                    Color.white.opacity(0.10)
                                    Image(systemName: "person.fill")
                                        .font(.system(size: 56))
                                        .foregroundStyle(.white.opacity(0.35))
                                }
                                .frame(width: 224, height: 224)
                            }
                            .resizable()
                            .scaledToFill()
                            .frame(width: 224, height: 224, alignment: .top)
                            .scaleEffect(isSpoiler ? 1.08 : 1.0)
                            .blur(radius: isSpoiler ? 16 : 0)
                            .animation(.easeInOut(duration: 0.25), value: isSpoiler)
                    }
                    .clipShape(Circle())
            }
            .buttonStyle(.card)
            .buttonBorderShape(.circle)
            .accessibilityLabel(isSpoiler ? "剧透关联角色" : primaryText)
            .frame(width: 224, height: 224)

            VStack(alignment: .center, spacing: 4) {
                if isSpoiler {
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(Color.white.opacity(0.22))
                        .frame(width: 148, height: 24)
                        .padding(.vertical, 1)

                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(Color.white.opacity(0.14))
                        .frame(width: 96, height: 18)
                        .padding(.vertical, 2)
                } else {
                    Text(primaryText)
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)

                    if let secondaryText, !secondaryText.isEmpty {
                        Text(secondaryText)
                            .font(.system(size: 18))
                            .foregroundStyle(.white.opacity(0.65))
                            .lineLimit(1)
                    }
                }
            }
            .frame(width: 224, alignment: .center)
            .animation(.easeInOut(duration: 0.25), value: isSpoiler)
            .offset(y: isFocused ? 16 : 0)
            .animation(.interactiveSpring(response: 0.35, dampingFraction: 0.82), value: isFocused)
        }
        .frame(width: 224)
    }
}

// MARK: - 番剧吐槽卡片 & 弹窗

struct DetailCommentCardView: View {
    let comment: BgmSubjectCommentDTO
    var cardWidth: CGFloat = 466
    var cardHeight: CGFloat = 230
    var accessibilityID: String? = nil
    let action: () -> Void

    private static let avatarProcessor = DownsamplingImageProcessor(size: CGSize(width: 80, height: 80))

    private var dateText: String {
        AnimeDetailMetadataBuilder.formatCommentDate(comment.updatedAt)
    }

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 12) {
                    KFImage(comment.user.avatar?.preferredURL)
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
                        Text(comment.user.displayName)
                            .font(.system(size: 22, weight: .semibold))
                            .foregroundStyle(.white)
                            .lineLimit(1)

                        HStack(spacing: 8) {
                            if !comment.collectionLabel.isEmpty {
                                Text(comment.collectionLabel)
                                    .font(.system(size: 17, weight: .medium))
                                    .foregroundStyle(.white.opacity(0.72))
                            }
                            if !dateText.isEmpty {
                                Text(dateText)
                                    .font(.system(size: 17))
                                    .foregroundStyle(.white.opacity(0.5))
                            }
                        }
                    }

                    Spacer(minLength: 4)

                    if comment.rate > 0 {
                        HStack(spacing: 4) {
                            Image(systemName: "star.fill")
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(.yellow)
                            Text("\(comment.rate)")
                                .font(.system(size: 17, weight: .bold))
                                .foregroundStyle(.white)
                        }
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(Color.white.opacity(0.14)))
                    }
                }

                Text(comment.comment)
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
        .optionalAccessibilityIdentifier(accessibilityID)
        .frame(width: cardWidth)
    }
}

struct DetailAllCommentsCardView: View {
    var size: CGFloat = 230
    var accessibilityID: String? = "detail_comments_all_button"
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 14) {
                Image(systemName: "bubble.left.and.text.bubble.right")
                    .font(.system(size: 40, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.92))

                Text("所有评论")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.9))
            }
            .frame(width: size, height: size)
            .background(Color.white.opacity(0.11))
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(.card)
        .optionalAccessibilityIdentifier(accessibilityID)
        .frame(width: size)
    }
}

struct DetailCommentReaderSheet: View {
    let comment: BgmSubjectCommentDTO
    let onClose: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            HStack(spacing: 16) {
                KFImage(comment.user.avatar?.preferredURL)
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
                    Text(comment.user.displayName)
                        .font(.title3.weight(.bold))
                    if !comment.collectionLabel.isEmpty {
                        Text(comment.collectionLabel)
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                }

                Spacer()

                if comment.rate > 0 {
                    Label("\(comment.rate) / 10", systemImage: "star.fill")
                        .font(.headline.weight(.bold))
                        .foregroundStyle(.yellow)
                }
            }

            ScrollView {
                Text(comment.comment)
                    .font(.body)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            HStack {
                Spacer()
                Button("关闭", action: onClose)
                    .buttonStyle(.borderedProminent)
                Spacer()
            }
        }
        .padding(60)
    }
}

struct DetailAllCommentsSheet: View {
    let comments: [BgmSubjectCommentDTO]
    let totalCount: Int
    let isLoadingMore: Bool
    let hasMoreComments: Bool
    let onLoadMore: () async -> Void
    let onClose: () -> Void

    @FocusState private var focusedCommentID: Int?
    @Namespace private var sheetFocusNamespace

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 14) {
                Text("评价")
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
                        DetailAllCommentRowView(
                            comment: item,
                            isFocused: focusedCommentID == item.id
                        )
                        .focusable(true)
                        .focused($focusedCommentID, equals: item.id)
                        .prefersDefaultFocus(index == 0, in: sheetFocusNamespace)
                        .accessibilityIdentifier("detail_all_comments_row_\(index)")
                        .onAppear {
                            triggerLoadMoreIfNeeded(index: index)
                        }

                        if index < comments.count - 1 {
                            Color.white.opacity(0.10)
                                .frame(height: 1)
                                .padding(.leading, 102)
                                .padding(.trailing, 32)
                        }
                    }

                    if isLoadingMore {
                        HStack(spacing: 12) {
                            ProgressView()
                                .tint(.white)
                            Text("正在加载更多评论...")
                                .font(.system(size: 20, weight: .medium))
                                .foregroundStyle(.white.opacity(0.7))
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 32)
                    } else if !hasMoreComments && !comments.isEmpty {
                        Text("已显示全部评论")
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
        .accessibilityIdentifier("detail_all_comments_sheet")
        .focusScope(sheetFocusNamespace)
        .onAppear {
            Task { @MainActor in
                await Task.yield()
                if focusedCommentID == nil {
                    focusedCommentID = comments.first?.id
                }
            }
        }
        .onChange(of: focusedCommentID) { _, newID in
            guard let newID,
                  let index = comments.firstIndex(where: { $0.id == newID }) else {
                return
            }
            triggerLoadMoreIfNeeded(index: index)
        }
        .onExitCommand {
            onClose()
        }
    }

    private func triggerLoadMoreIfNeeded(index: Int) {
        guard hasMoreComments, !isLoadingMore else { return }
        if index >= comments.count - 5 {
            Task {
                await onLoadMore()
            }
        }
    }
}

private struct DetailAllCommentRowView: View {
    let comment: BgmSubjectCommentDTO
    let isFocused: Bool

    private static let avatarProcessor = DownsamplingImageProcessor(size: CGSize(width: 112, height: 112))

    private var dateTimeText: String {
        AnimeDetailMetadataBuilder.formatCommentDateTime(comment.updatedAt)
    }

    var body: some View {
        HStack(alignment: .top, spacing: 20) {
            KFImage(comment.user.avatar?.preferredURL)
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
                    Text(comment.user.displayName)
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.76))
                        .lineLimit(1)

                    if !comment.collectionLabel.isEmpty {
                        Text(comment.collectionLabel)
                            .font(.system(size: 16, weight: .medium))
                            .foregroundStyle(.white.opacity(0.62))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 3)
                            .background(Capsule().fill(Color.white.opacity(0.10)))
                    }

                    Spacer(minLength: 16)

                    if comment.rate > 0 {
                        StarRatingView(
                            score: Double(min(max(comment.rate, 0), 10)),
                            starSize: 18,
                            starSpacing: 3
                        )
                        .foregroundStyle(Color(red: 0.98, green: 0.76, blue: 0.24))
                    }
                }

                Text(comment.comment)
                    .font(.system(size: 25, weight: .regular))
                    .foregroundStyle(.white.opacity(0.95))
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)

                if !dateTimeText.isEmpty {
                    Text(dateTimeText)
                        .font(.system(size: 18, weight: .medium))
                        .foregroundStyle(.white.opacity(0.46))
                        .padding(.top, 2)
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

// MARK: - 完整简介弹窗（参考角色详情页，无关闭按钮，支持长文本滚动）

struct DetailFullInfoSheetView: View {
    let title: String
    let subtitle: String?
    let bodyText: String
    let onClose: () -> Void

    @FocusState private var focusedArea: ReaderSheetFocus?
    @Namespace private var sheetFocusScope

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            VStack(alignment: .leading, spacing: 8) {
                Text(title)
                    .font(.title.bold())

                if let subtitle, !subtitle.isEmpty, subtitle != title {
                    Text(subtitle)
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
                Text(bodyText)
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

// MARK: - 底部深色信息与标签区

struct DetailFooterInfoTagsView: View {
    let infoItems: [DetailInfoRowItem]
    let tagGroups: [DetailTagGroupItem]
    var availableWidth: CGFloat = 1800

    private enum FooterColumn: Hashable {
        case info
        case tags
    }

    @FocusState private var focusedColumn: FooterColumn?

    private var columnWidth: CGFloat {
        floor(max(900, availableWidth) / 3)
    }

    var body: some View {
        HStack(alignment: .top, spacing: 40) {
            if !infoItems.isEmpty {
                footerColumn(
                    title: "信息",
                    rows: infoItems.map { ($0.id, $0.title, $0.value) },
                    column: .info
                )
                .frame(width: columnWidth, alignment: .leading)
            }

            if !tagGroups.isEmpty {
                footerColumn(
                    title: "标签",
                    rows: tagGroups.map { ($0.id, $0.title, $0.value) },
                    column: .tags
                )
                .frame(width: columnWidth, alignment: .leading)
            }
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

    @ViewBuilder
    private func footerColumn(
        title: String,
        rows: [(id: String, title: String, value: String)],
        column: FooterColumn
    ) -> some View {
        let isFocused = focusedColumn == column
        VStack(alignment: .leading, spacing: 26) {
            Text(title)
                .font(.system(size: 34, weight: .bold))
                .foregroundStyle(.white)

            VStack(alignment: .leading, spacing: 22) {
                ForEach(rows, id: \.id) { row in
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
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(Color.white.opacity(isFocused ? 0.06 : 0))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(Color.white.opacity(isFocused ? 0.18 : 0), lineWidth: 1)
        )
        .focusable(true)
        .focused($focusedColumn, equals: column)
        .animation(.easeInOut(duration: 0.18), value: isFocused)
    }
}

private extension View {
    @ViewBuilder
    func optionalAccessibilityIdentifier(_ identifier: String?) -> some View {
        if let identifier {
            self.accessibilityIdentifier(identifier)
        } else {
            self
        }
    }
}
