//
//  EpisodeDetailMetadataBuilder.swift
//  AniTV
//
//  Created by Codex on 2026/12/26.
//

import CoreGraphics
import Foundation

nonisolated struct EpisodeBackdropResolution: Equatable, Sendable {
    let url: URL?
    let needsBGMCrop: Bool
}

nonisolated enum EpisodeDetailMetadataBuilder {
    private static let excludedInheritedInfoIDs: Set<String> = ["releaseDate", "episodes"]

    /// 按「单集剧照 → 剧集 TMDB Backdrop → BGM 海报裁切」优先级解析单集详情背景。
    static func resolveBackdrop(
        stillURL: URL?,
        subjectBackdropURL: URL?,
        bgmPosterURL: URL?
    ) -> EpisodeBackdropResolution {
        if let stillURL {
            return EpisodeBackdropResolution(url: stillURL, needsBGMCrop: false)
        }
        if let subjectBackdropURL {
            return EpisodeBackdropResolution(url: subjectBackdropURL, needsBGMCrop: false)
        }
        if let bgmPosterURL {
            return EpisodeBackdropResolution(url: bgmPosterURL, needsBGMCrop: true)
        }
        return EpisodeBackdropResolution(url: nil, needsBGMCrop: false)
    }

    static func formattedEpisodeNumber(for episode: BgmEpisodeInfo) -> String {
        let value = episode.ep > 0 ? episode.ep : episode.sort
        if value.rounded() == value {
            return String(Int(value))
        }
        return String(value)
    }

    /// 单集主标题：优先纯中文单集名，空则回退原名，均空则回退「第 X 集」。
    static func episodeDisplayTitle(episode: BgmEpisodeInfo) -> String {
        let cn = episode.nameCN.trimmingCharacters(in: .whitespacesAndNewlines)
        if !cn.isEmpty { return cn }
        let raw = episode.name.trimmingCharacters(in: .whitespacesAndNewlines)
        if !raw.isEmpty { return raw }
        return "第 \(formattedEpisodeNumber(for: episode)) 集"
    }

    /// 首屏简介：复用剧集页的分集简介清洗逻辑（去掉末尾制作人员段落）。
    static func heroSynopsis(from rawDesc: String) -> String {
        let cleaned = AnimeDetailMetadataBuilder.cleanedEpisodeSynopsis(rawDesc)
        return cleaned.isEmpty ? "暂无简介" : cleaned
    }

    /// 简介弹窗正文：保留完整段落与制作人员信息。
    static func fullSynopsis(from rawDesc: String) -> String {
        let normalized = rawDesc
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return normalized.isEmpty ? "暂无简介" : normalized
    }

    /// 格式化单集时长为 `HH:mm:ss`；无有效时长时返回 `nil`（不展示）。
    static func formatDuration(rawDuration: String, durationSeconds: Int) -> String? {
        let trimmed = rawDuration.trimmingCharacters(in: .whitespacesAndNewlines)

        if trimmed.contains(":") {
            let parts = trimmed.split(separator: ":").compactMap { Int($0.trimmingCharacters(in: .whitespaces)) }
            if parts.count == 3 {
                return String(format: "%02d:%02d:%02d", max(0, parts[0]), max(0, parts[1]), max(0, parts[2]))
            }
            if parts.count == 2 {
                return String(format: "00:%02d:%02d", max(0, parts[0]), max(0, parts[1]))
            }
        }

        if durationSeconds > 0 {
            return formatClockString(seconds: durationSeconds)
        }

        if !trimmed.isEmpty {
            let parsed = BgmP1ValueParser.parseDurationSeconds(trimmed)
            if parsed > 0 {
                return formatClockString(seconds: parsed)
            }
            return trimmed
        }

        return nil
    }

    /// 从上级番剧信息项中过滤掉「发行时间」和「集数」，仅保留出品地区、动画制作、Copyright 等继承字段。
    static func inheritedSubjectInfoItems(from subjectInfoItems: [DetailInfoRowItem]) -> [DetailInfoRowItem] {
        subjectInfoItems.filter { item in
            !excludedInheritedInfoIDs.contains(item.id)
                && !item.value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
    }

    /// 组装单集底部「信息」列：首播时间 → 时长 → 上级继承信息项（空值省略）。
    static func buildInfoItems(
        episode: BgmEpisodeInfo,
        inheritedItems: [DetailInfoRowItem]
    ) -> [DetailInfoRowItem] {
        var items: [DetailInfoRowItem] = []

        let airdate = episode.airdate.trimmingCharacters(in: .whitespacesAndNewlines)
        if !airdate.isEmpty {
            items.append(DetailInfoRowItem(id: "airdate", title: "首播时间", value: airdate))
        }

        if let durationText = formatDuration(rawDuration: episode.duration, durationSeconds: episode.durationSeconds),
           !durationText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            items.append(DetailInfoRowItem(id: "duration", title: "时长", value: durationText))
        }

        items.append(contentsOf: inheritedSubjectInfoItems(from: inheritedItems))
        return items
    }

    /// 未看或有未播完进度时均视作「未已看」，点击勾号按钮会标记为已看；仅无本地进度且远端已看时视作「已看」。
    static func isEffectivelyWatched(isRemoteWatched: Bool, localResumeSeconds: Int) -> Bool {
        localResumeSeconds <= 0 && isRemoteWatched
    }

    /// 有未播完进度时展示「继续播放」，其余情况（未播/已播完）展示「立刻播放」。
    static func playButtonTitle(localResumeSeconds: Int) -> String {
        localResumeSeconds > 0 ? "继续播放" : "立刻播放"
    }

    /// 未看/未看完态展示 `circle.dotted`，已看态展示 `checkmark`。
    static func watchedButtonSystemImage(isEffectivelyWatched: Bool) -> String {
        isEffectivelyWatched ? "checkmark" : "circle.dotted"
    }

    private static func formatClockString(seconds: Int) -> String {
        let clamped = max(0, seconds)
        let hours = clamped / 3600
        let minutes = (clamped % 3600) / 60
        let secs = clamped % 60
        return String(format: "%02d:%02d:%02d", hours, minutes, secs)
    }
}
