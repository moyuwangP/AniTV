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
    let onSelect: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Button(action: onSelect) {
                KFImage(item.posterURL)
                    .resizable()
                    .placeholder {
                        HomePosterLoadingSurface()
                    }
                    .fade(duration: 0.2)
                    .aspectRatio(contentMode: .fill)
                    .frame(width: 258, height: 366)
                    .clipped()
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .buttonStyle(.card)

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
    var action: () -> Void = {}

    var body: some View {
        VStack(alignment: .center, spacing: 16) {
            Button(action: action) {
                Color.white.opacity(0.10)
                    .frame(width: 224, height: 224)
                    .overlay(alignment: .top) {
                        KFImage(imageURL)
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
                    }
                    .clipShape(Circle())
            }
            .buttonStyle(.card)
            .buttonBorderShape(.circle)
            .frame(width: 224, height: 224)

            VStack(alignment: .center, spacing: 4) {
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
            .frame(width: 224, alignment: .center)
            .offset(y: isFocused ? 16 : 0)
            .animation(.interactiveSpring(response: 0.35, dampingFraction: 0.82), value: isFocused)
        }
        .frame(width: 224)
    }
}

// MARK: - 番剧吐槽卡片 & 弹窗

struct DetailCommentCardView: View {
    let comment: BgmSubjectCommentDTO
    let action: () -> Void

    private var dateText: String {
        guard comment.updatedAt > 0 else { return "" }
        let date = Date(timeIntervalSince1970: TimeInterval(comment.updatedAt))
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: date)
    }

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 12) {
                    KFImage(comment.user.avatar?.preferredURL)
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
                            .font(.callout.weight(.semibold))
                            .foregroundStyle(.white)
                            .lineLimit(1)

                        HStack(spacing: 8) {
                            if !comment.collectionLabel.isEmpty {
                                Text(comment.collectionLabel)
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(.white.opacity(0.75))
                            }
                            if !dateText.isEmpty {
                                Text(dateText)
                                    .font(.caption2)
                                    .foregroundStyle(.white.opacity(0.5))
                            }
                        }
                    }

                    Spacer(minLength: 4)

                    if comment.rate > 0 {
                        HStack(spacing: 4) {
                            Image(systemName: "star.fill")
                                .font(.caption2)
                                .foregroundStyle(.yellow)
                            Text("\(comment.rate)")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(.white)
                        }
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(Color.white.opacity(0.14)))
                    }
                }

                Text(comment.comment)
                    .font(.callout)
                    .foregroundStyle(.white.opacity(0.88))
                    .lineLimit(4)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)

                Spacer(minLength: 0)
            }
            .padding(20)
            .frame(width: 480, height: 230, alignment: .topLeading)
            .background(Color.white.opacity(0.11))
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(.card)
        .frame(width: 480)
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

// MARK: - 底部深色信息与标签区

struct DetailFooterInfoTagsView: View {
    let infoItems: [DetailInfoRowItem]
    let tagGroups: [DetailTagGroupItem]

    private enum FooterColumn: Hashable {
        case info
        case tags
    }

    @FocusState private var focusedColumn: FooterColumn?

    var body: some View {
        HStack(alignment: .top, spacing: 40) {
            if !infoItems.isEmpty {
                footerColumn(
                    title: "信息",
                    rows: infoItems.map { ($0.id, $0.title, $0.value) },
                    column: .info
                )
                .frame(width: 600, alignment: .leading)
            }

            if !tagGroups.isEmpty {
                footerColumn(
                    title: "标签",
                    rows: tagGroups.map { ($0.id, $0.title, $0.value) },
                    column: .tags
                )
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(.horizontal, 60)
        .padding(.top, 52)
        .padding(.bottom, 84)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(red: 0.149, green: 0.149, blue: 0.149))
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
