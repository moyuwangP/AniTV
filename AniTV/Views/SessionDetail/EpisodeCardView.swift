//
//  EpisodeCardView.swift
//  AniTV
//
//  Created by Feiran Yang on 2026/2/13.
//


import SwiftUI
import Kingfisher

struct EpisodeCardView: View {
    let episodeInfo: BgmEpisodeInfo
    let sessionTitle: String
    let stillURL: URL? // 单集截图
    let isWatched: Bool
    var isFocused: Bool = false
    var precomputedTitleLine: String? = nil
    var precomputedSynopsis: String? = nil
    var precomputedAirdate: String? = nil
    var accessibilityID: String? = nil
    var onMoveUp: (() -> Void)? = nil
    var onOpenDetail: (() -> Void)? = nil
    let onOpenPlayer: () -> Void
    let onToggleWatched: () -> Void

    private static let stillProcessor = DownsamplingImageProcessor(size: CGSize(width: 640, height: 360))

    private var formattedEpisodeNumber: String {
        let value = episodeInfo.ep > 0 ? episodeInfo.ep : episodeInfo.sort
        if value.rounded() == value {
            return String(Int(value))
        }
        return String(value)
    }

    private var episodeTitleLine: String {
        if let precomputedTitleLine {
            return precomputedTitleLine
        }
        let cnTitle = episodeInfo.nameCN.trimmingCharacters(in: .whitespacesAndNewlines)
        let rawTitle = episodeInfo.name.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedTitle = cnTitle.isEmpty ? rawTitle : cnTitle
        if resolvedTitle.isEmpty {
            return "第 \(formattedEpisodeNumber) 集"
        }
        return "第 \(formattedEpisodeNumber) 集：\(resolvedTitle)"
    }

    private var cleanedSynopsis: String {
        if let precomputedSynopsis {
            return precomputedSynopsis
        }
        let synopsis = AnimeDetailMetadataBuilder.cleanedEpisodeSynopsis(episodeInfo.desc)
        return synopsis.isEmpty ? " " : synopsis
    }

    private var formattedAirdate: String {
        if let precomputedAirdate {
            return precomputedAirdate
        }
        let dateText = AnimeDetailMetadataBuilder.formatEpisodeAirdate(episodeInfo.airdate)
        return dateText.isEmpty ? " " : dateText
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Button(action: onOpenPlayer) {
                ZStack(alignment: .topTrailing) {
                    if let stillURL {
                        KFImage(stillURL)
                            .setProcessor(Self.stillProcessor)
                            .cacheOriginalImage()
                            .cancelOnDisappear(true)
                            .resizable()
                            .placeholder {
                                placeholderView
                            }
                            .aspectRatio(contentMode: .fill)
                            .frame(width: 320, height: 180)
                            .clipped()
                    } else {
                        placeholderView
                            .frame(width: 320, height: 180)
                    }

                    if isWatched {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 24, weight: .semibold))
                            .foregroundStyle(.white, Color.black.opacity(0.6))
                            .padding(10)
                    }
                }
                .frame(width: 320, height: 180)
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                .accessibilityHidden(true)
            }
            .buttonStyle(.card)
            .accessibilityLabel(episodeTitleLine)
            .accessibilityValue(isFocused ? "focused" : "")
            .optionalAccessibilityIdentifier(accessibilityID)
            .onMoveCommand { direction in
                if direction == .up {
                    onMoveUp?()
                }
            }
            .contextMenu {
                if let onOpenDetail {
                    Button("前往单集", action: onOpenDetail)
                }
                Button(isWatched ? "撤销观看状态" : "标记为已观看", action: onToggleWatched)
            }

            VStack(alignment: .leading, spacing: 6) {
                Text(episodeTitleLine)
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)

                Text(cleanedSynopsis)
                    .font(.system(size: 18))
                    .foregroundStyle(.white.opacity(0.68))
                    .lineLimit(3, reservesSpace: true)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)

                Text(formattedAirdate)
                    .font(.system(size: 17))
                    .foregroundStyle(.white.opacity(0.5))
                    .lineLimit(1)
            }
            .frame(width: 320, alignment: .leading)
            .offset(y: isFocused ? 14 : 0)
            .animation(.interactiveSpring(response: 0.35, dampingFraction: 0.82), value: isFocused)
        }
        .frame(width: 320, alignment: .leading)
    }

    private var placeholderView: some View {
        ZStack {
            Color.white.opacity(0.12)
            Image(systemName: "photo.badge.questionmark")
                .font(.title)
                .foregroundColor(.white.opacity(0.45))
        }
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
