//
//  EpisodeSkeletonCardView.swift
//  AniTV
//
//  Created by Codex on 2026/11/1.
//

import SwiftUI

struct EpisodeSkeletonCardView: View {
    @State private var isAnimating = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            // 16:9 占位封面
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(Color.white.opacity(isAnimating ? 0.16 : 0.08))
                .frame(width: 320, height: 180)

            // 无框下方文字占位：单行标题 + 3行简介 + 播出日期
            VStack(alignment: .leading, spacing: 8) {
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(Color.white.opacity(isAnimating ? 0.26 : 0.14))
                    .frame(width: 220, height: 22)

                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(Color.white.opacity(isAnimating ? 0.18 : 0.09))
                    .frame(width: 300, height: 16)

                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(Color.white.opacity(isAnimating ? 0.18 : 0.09))
                    .frame(width: 280, height: 16)

                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(Color.white.opacity(isAnimating ? 0.18 : 0.09))
                    .frame(width: 210, height: 16)

                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(Color.white.opacity(isAnimating ? 0.15 : 0.08))
                    .frame(width: 150, height: 16)
                    .padding(.top, 2)
            }
            .frame(width: 320, alignment: .leading)
        }
        .frame(width: 320, alignment: .leading)
        .onAppear {
            withAnimation(
                .easeInOut(duration: 1.1)
                .repeatForever(autoreverses: true)
            ) {
                isAnimating = true
            }
        }
    }
}
