//
//  AnimePosterCardView.swift
//  AniTV
//
//  Created by Codex on 2026/11/25.
//

import SwiftUI
import Kingfisher

struct HomePosterCard: View {
    let item: HomePosterItem
    var shouldBlurNSFW: Bool = false
    let action: () -> Void

    var body: some View {
        let shouldMaskCover = shouldBlurNSFW && item.isNSFW
        Button(action: action) {
            VStack(alignment: .leading, spacing: 0) {
                ZStack {
                    KFImage(item.posterURL)
                        .resizable()
                        .placeholder {
                            HomePosterLoadingSurface()
                        }
                        .fade(duration: 0.2)
                        .aspectRatio(contentMode: .fill)
                        .frame(width: 258, height: 366)
                        .blur(radius: shouldMaskCover ? 24 : 0)
                        .clipped()

                    if shouldMaskCover {
                        HStack(spacing: 6) {
                            Image(systemName: "eye.slash.fill")
                            Text("NSFW")
                        }
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(
                            Capsule()
                                .fill(Color.black.opacity(0.6))
                        )
                    }
                }
                .frame(width: 258, height: 366)
                .clipped()

                VStack(alignment: .leading, spacing: 6) {
                    Text(item.title)
                        .font(.headline.weight(.semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)

                    if let progressText = item.progressText {
                        Text(progressText)
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.white.opacity(0.72))
                            .lineLimit(1)
                    } else if !item.subtitle.isEmpty {
                        Text(item.subtitle)
                            .font(.caption)
                            .foregroundStyle(.white.opacity(0.58))
                            .lineLimit(1)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 12)
                .frame(width: 258, alignment: .leading)
                .background(Color.white.opacity(0.08))
            }
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.card)
        .frame(width: 258)
    }
}

struct HomePosterSkeletonCard: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HomePosterLoadingSurface()
                .frame(width: 258, height: 366)

            VStack(alignment: .leading, spacing: 8) {
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(.white.opacity(0.22))
                    .frame(width: 180, height: 18)

                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(.white.opacity(0.14))
                    .frame(width: 110, height: 14)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 12)
            .frame(width: 258, alignment: .leading)
            .background(Color.white.opacity(0.08))
        }
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .redacted(reason: .placeholder)
    }
}

struct HomePosterLoadingSurface: View {
    @State private var pulse = false

    var body: some View {
        ZStack {
            Color.white.opacity(pulse ? 0.18 : 0.08)

            Image(systemName: "photo")
                .font(.largeTitle)
                .foregroundStyle(.white.opacity(0.24))
        }
        .animation(
            .easeInOut(duration: 0.85).repeatForever(autoreverses: true),
            value: pulse
        )
        .onAppear {
            pulse = true
        }
    }
}
