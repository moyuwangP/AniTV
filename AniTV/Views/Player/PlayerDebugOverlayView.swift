//
//  PlayerDebugOverlayView.swift
//  AniTV
//
//  Created by Codex on 2026/11/28.
//

import AVFoundation
import CoreMedia
import SwiftUI

enum DanmakuDebugStatus: Equatable, Sendable {
    case loading
    case matchMissed
    case loadFailed
    case loaded(Int)

    nonisolated var formattedText: String {
        switch self {
        case .loading:
            return "LOADING"
        case .matchMissed:
            return "MATCH MISSED"
        case .loadFailed:
            return "LOAD FAILED"
        case .loaded(let count):
            return "\(count) LOADED"
        }
    }
}

struct PlayerDebugSnapshot: Equatable, Sendable {
    let playbackURL: String
    let videoFormat: String
    let audioFormat: String
    let resolution: String
    let averageVideoBitrate: String
    let averageAudioBitrate: String
    let connectionSpeed: String
    let networkActivity: String
    let bufferHealth: String
    let frameDrop: String
    let skippedAds: String
    let aniSkipIntervals: String
    let danmakuStatus: String

    nonisolated var formattedReport: String {
        """
        PLAYBACK URL: \(playbackURL)

        VIDEO FORMAT: \(videoFormat)
        AUDIO FORMAT: \(audioFormat)
        RESOLUTION: \(resolution)
        AVERAGE VIDEO BITRATE: \(averageVideoBitrate)
        AVERAGE AUDIO BITRATE: \(averageAudioBitrate)

        CONNECTION SPEED: \(connectionSpeed)
        NETWORK ACTIVITY: \(networkActivity)
        BUFFER HEALTH: \(bufferHealth)

        FRAME DROP: \(frameDrop)

        SKIPPED ADS: \(skippedAds)
        ANISKIP INTERVALS: \(aniSkipIntervals)
        DANMAKU STATUS: \(danmakuStatus)
        """
    }

    nonisolated static func formatBitrateMbps(_ bitsPerSecond: Double) -> String {
        guard bitsPerSecond.isFinite, bitsPerSecond > 0 else { return "N/A" }
        return String(format: "%.2f Mbps", bitsPerSecond / 1_000_000)
    }

    nonisolated static func formatSpeed(_ bitsPerSecond: Double) -> String {
        guard bitsPerSecond.isFinite, bitsPerSecond > 0 else { return "0 Kbps" }
        if bitsPerSecond >= 1_000_000 {
            return String(format: "%.2f Mbps", bitsPerSecond / 1_000_000)
        }
        return String(format: "%.0f Kbps", bitsPerSecond / 1_000)
    }

    nonisolated static func formatBytes(_ bytes: Int64) -> String {
        let clamped = max(0, bytes)
        if clamped >= 1_048_576 {
            return String(format: "%.2f MB", Double(clamped) / 1_048_576)
        }
        if clamped >= 1_024 {
            return String(format: "%.0f KB", Double(clamped) / 1_024)
        }
        return "\(clamped) B"
    }

    nonisolated static func formatAniSkipIntervals(_ plan: EpisodeSkipPlan) -> String {
        var parts: [String] = []
        if let op = plan.op {
            parts.append(String(format: "OP[%.2f, %.2f]", op.startTime, op.endTime))
        }
        if let ed = plan.ed {
            parts.append(String(format: "ED[%.2f, %.2f]", ed.startTime, ed.endTime))
        }
        guard !parts.isEmpty else {
            return "NONE"
        }
        if let remoteLength = plan.remoteEpisodeLength,
           remoteLength.isFinite,
           remoteLength > 0 {
            parts.append(String(format: "MATCHED EPISODE LENGTH: %.2f", remoteLength))
        }
        return parts.joined(separator: ", ")
    }

    nonisolated static func formatSkippedAds(_ stats: HlsSkippedAdsStats) -> String {
        String(format: "%d (%.2fs)", stats.fragmentCount, stats.durationSeconds)
    }

    @MainActor
    static func collect(
        player: AVPlayer,
        playbackURL: String?,
        episodeSkipPlan: EpisodeSkipPlan,
        danmakuStatus: DanmakuDebugStatus,
        skippedAds: HlsSkippedAdsStats,
        previousBytesTransferred: inout Int64
    ) async -> PlayerDebugSnapshot {
        let resolvedURL = (playbackURL?.isEmpty == false ? playbackURL! : nil)
            ?? (player.currentItem?.asset as? AVURLAsset)?.url.absoluteString
            ?? "N/A"

        guard let item = player.currentItem else {
            return PlayerDebugSnapshot(
                playbackURL: resolvedURL,
                videoFormat: "N/A",
                audioFormat: "N/A",
                resolution: "N/A",
                averageVideoBitrate: "N/A",
                averageAudioBitrate: "N/A",
                connectionSpeed: "0 Kbps",
                networkActivity: "0 B",
                bufferHealth: "0.00 s",
                frameDrop: "0 of 0",
                skippedAds: formatSkippedAds(skippedAds),
                aniSkipIntervals: formatAniSkipIntervals(episodeSkipPlan),
                danmakuStatus: danmakuStatus.formattedText
            )
        }

        let events = item.accessLog()?.events ?? []
        let lastEvent = events.last

        var videoTrack: AVAssetTrack?
        var audioTrack: AVAssetTrack?
        for itemTrack in item.tracks {
            guard let assetTrack = itemTrack.assetTrack else { continue }
            if videoTrack == nil, assetTrack.mediaType == .video, itemTrack.isEnabled {
                videoTrack = assetTrack
            } else if audioTrack == nil, assetTrack.mediaType == .audio, itemTrack.isEnabled {
                audioTrack = assetTrack
            }
        }
        if videoTrack == nil {
            videoTrack = item.tracks.first(where: { $0.assetTrack?.mediaType == .video })?.assetTrack
        }
        if audioTrack == nil {
            audioTrack = item.tracks.first(where: { $0.assetTrack?.mediaType == .audio })?.assetTrack
        }

        let videoDescriptions = (try? await videoTrack?.load(.formatDescriptions)) ?? []
        let audioDescriptions = (try? await audioTrack?.load(.formatDescriptions)) ?? []
        let nominalFPS = Double((try? await videoTrack?.load(.nominalFrameRate)) ?? 0)
        let naturalSize = (try? await videoTrack?.load(.naturalSize)) ?? .zero
        let preferredTransform = (try? await videoTrack?.load(.preferredTransform)) ?? .identity
        let estimatedVideoRate = Double((try? await videoTrack?.load(.estimatedDataRate)) ?? 0)
        let estimatedAudioRate = Double((try? await audioTrack?.load(.estimatedDataRate)) ?? 0)

        let videoFormat = formatVideoDescription(videoDescriptions.first)
        let audioFormat = formatAudioDescription(audioDescriptions.first)

        var displaySize = item.presentationSize
        if displaySize.width <= 0 || displaySize.height <= 0 {
            let transformed = naturalSize.applying(preferredTransform)
            displaySize = CGSize(width: abs(transformed.width), height: abs(transformed.height))
        }
        let resolution: String = {
            guard displaySize.width > 0, displaySize.height > 0 else { return "N/A" }
            let w = Int(displaySize.width.rounded())
            let h = Int(displaySize.height.rounded())
            if nominalFPS > 0 {
                let fpsStr = nominalFPS.rounded() == nominalFPS
                    ? "\(Int(nominalFPS))"
                    : String(format: "%.2f", nominalFPS)
                return "\(w)x\(h)@\(fpsStr)"
            }
            return "\(w)x\(h)"
        }()

        let avgVideoBps: Double = {
            if let v = lastEvent?.averageVideoBitrate, v > 0 { return v }
            if estimatedVideoRate > 0 { return estimatedVideoRate }
            if let v = lastEvent?.indicatedAverageBitrate, v > 0 { return v }
            if let v = lastEvent?.indicatedBitrate, v > 0 { return v }
            return 0
        }()
        let avgAudioBps: Double = {
            if let a = lastEvent?.averageAudioBitrate, a > 0 { return a }
            if estimatedAudioRate > 0 { return estimatedAudioRate }
            return 0
        }()

        let observedBitrate = max(0, lastEvent?.observedBitrate ?? 0)
        let totalBytesTransferred = events.reduce(Int64(0)) { $0 + max(0, $1.numberOfBytesTransferred) }
        let deltaBytes: Int64
        if previousBytesTransferred > 0, totalBytesTransferred >= previousBytesTransferred {
            deltaBytes = totalBytesTransferred - previousBytesTransferred
        } else {
            deltaBytes = totalBytesTransferred
        }
        previousBytesTransferred = totalBytesTransferred

        let currentTime = player.currentTime()
        let bufferSeconds: Double = {
            guard currentTime.isValid, currentTime.seconds.isFinite else { return 0 }
            let nowSec = currentTime.seconds
            var bufferedAhead: Double = 0
            for value in item.loadedTimeRanges {
                let range = value.timeRangeValue
                let start = range.start.seconds
                let end = start + range.duration.seconds
                if start.isFinite, end.isFinite, nowSec >= start - 0.5, end > nowSec {
                    bufferedAhead = max(bufferedAhead, end - nowSec)
                }
            }
            return bufferedAhead
        }()

        let droppedFrames = events.reduce(0) { $0 + max(0, $1.numberOfDroppedVideoFrames) }
        let watchedSeconds = events.reduce(0.0) { $0 + max(0, $1.durationWatched) }
        let effectiveFPS = nominalFPS > 0 ? nominalFPS : 24.0
        let totalFrames = max(droppedFrames, Int((watchedSeconds * effectiveFPS).rounded()) + droppedFrames)

        return PlayerDebugSnapshot(
            playbackURL: resolvedURL,
            videoFormat: videoFormat,
            audioFormat: audioFormat,
            resolution: resolution,
            averageVideoBitrate: formatBitrateMbps(avgVideoBps),
            averageAudioBitrate: formatBitrateMbps(avgAudioBps),
            connectionSpeed: formatSpeed(observedBitrate),
            networkActivity: formatBytes(deltaBytes),
            bufferHealth: String(format: "%.2f s", bufferSeconds),
            frameDrop: "\(droppedFrames) of \(totalFrames)",
            skippedAds: formatSkippedAds(skippedAds),
            aniSkipIntervals: formatAniSkipIntervals(episodeSkipPlan),
            danmakuStatus: danmakuStatus.formattedText
        )
    }

    private nonisolated static func fourCCString(_ code: FourCharCode) -> String {
        let bytes: [UInt8] = [
            UInt8((code >> 24) & 0xFF),
            UInt8((code >> 16) & 0xFF),
            UInt8((code >> 8) & 0xFF),
            UInt8(code & 0xFF)
        ]
        let chars = bytes.map { (32...126).contains($0) ? Character(UnicodeScalar($0)) : "?" }
        return String(chars).trimmingCharacters(in: .whitespaces).uppercased()
    }

    private nonisolated static func formatVideoDescription(_ desc: CMFormatDescription?) -> String {
        guard let desc else { return "N/A" }
        let subType = CMFormatDescriptionGetMediaSubType(desc)
        let rawFourCC = fourCCString(subType)

        var codec: String
        var isDolbyVision = ["DVH1", "DVHE", "DVA1", "DVAV"].contains(rawFourCC)
        switch subType {
        case kCMVideoCodecType_H264:
            codec = "H264"
        case kCMVideoCodecType_HEVC, kCMVideoCodecType_HEVCWithAlpha:
            codec = "HEVC"
        default:
            if rawFourCC == "DVH1" || rawFourCC == "DVHE" {
                codec = "HEVC"
            } else if rawFourCC == "DVA1" || rawFourCC == "DVAV" {
                codec = "H264"
            } else if rawFourCC == "AV01" {
                codec = "AV1"
            } else if rawFourCC == "VP09" {
                codec = "VP9"
            } else {
                codec = rawFourCC.isEmpty ? "UNKNOWN" : rawFourCC
            }
        }

        let extensions = CMFormatDescriptionGetExtensions(desc) as? [CFString: Any]
        if !isDolbyVision,
           let atoms = extensions?[kCMFormatDescriptionExtension_SampleDescriptionExtensionAtoms] as? [String: Any] {
            let atomKeys = Set(atoms.keys.map { $0.lowercased() })
            if !atomKeys.isDisjoint(with: ["dvcc", "dvvc", "dvwc", "dvh1", "dvhe", "dva1", "dvav"]) {
                isDolbyVision = true
            }
        }

        let transfer = extensions?[kCMFormatDescriptionExtension_TransferFunction] as? String
        let dynamicRange: String
        if isDolbyVision {
            dynamicRange = "DV"
        } else if transfer == (kCMFormatDescriptionTransferFunction_SMPTE_ST_2084_PQ as String) {
            dynamicRange = "HDR10"
        } else if transfer == (kCMFormatDescriptionTransferFunction_ITU_R_2100_HLG as String) {
            dynamicRange = "HLG"
        } else {
            dynamicRange = "SDR"
        }

        let primaries = extensions?[kCMFormatDescriptionExtension_ColorPrimaries] as? String
        let colorSpace: String
        if primaries == (kCMFormatDescriptionColorPrimaries_ITU_R_2020 as String) {
            colorSpace = "BT.2020"
        } else if primaries == (kCMFormatDescriptionColorPrimaries_P3_D65 as String) {
            colorSpace = "DCI-P3"
        } else if primaries == (kCMFormatDescriptionColorPrimaries_ITU_R_709_2 as String) {
            colorSpace = "BT.709"
        } else if primaries == (kCMFormatDescriptionColorPrimaries_SMPTE_C as String)
                    || primaries == (kCMFormatDescriptionColorPrimaries_EBU_3213 as String) {
            colorSpace = "BT.601"
        } else {
            colorSpace = dynamicRange == "SDR" ? "BT.709" : "BT.2020"
        }

        return "\(codec), \(dynamicRange), \(colorSpace)"
    }

    private nonisolated static func formatAudioDescription(_ desc: CMFormatDescription?) -> String {
        guard let desc,
              let asbd = CMAudioFormatDescriptionGetStreamBasicDescription(desc)?.pointee else {
            return "N/A"
        }

        let codec: String
        switch asbd.mFormatID {
        case kAudioFormatMPEG4AAC, kAudioFormatMPEG4AAC_HE, kAudioFormatMPEG4AAC_HE_V2, kAudioFormatMPEG4AAC_LD, kAudioFormatMPEG4AAC_ELD:
            codec = "AAC"
        case kAudioFormatAC3:
            codec = "AC3"
        case kAudioFormatEnhancedAC3:
            codec = "EAC3"
        case kAudioFormatFLAC:
            codec = "FLAC"
        case kAudioFormatOpus:
            codec = "OPUS"
        case kAudioFormatMPEGLayer3:
            codec = "MP3"
        case kAudioFormatAppleLossless:
            codec = "ALAC"
        case kAudioFormatLinearPCM:
            codec = "PCM"
        default:
            let cc = fourCCString(asbd.mFormatID)
            codec = cc.isEmpty ? "UNKNOWN" : cc
        }

        var parts = [codec]
        if asbd.mSampleRate > 0 {
            let khz = asbd.mSampleRate / 1_000.0
            if khz.rounded() == khz {
                parts.append("\(Int(khz))kHz")
            } else {
                parts.append(String(format: "%.1fkHz", khz))
            }
        }

        if asbd.mChannelsPerFrame > 0 {
            switch asbd.mChannelsPerFrame {
            case 1:
                parts.append("MONO 1.0")
            case 2:
                parts.append("STEREO 2.0")
            case 6:
                parts.append("5.1")
            case 8:
                parts.append("7.1")
            default:
                parts.append("\(asbd.mChannelsPerFrame)CH")
            }
        }

        return parts.joined(separator: ", ")
    }
}

struct PlayerDebugOverlayView: View {
    let snapshot: PlayerDebugSnapshot

    var body: some View {
        Text(snapshot.formattedReport)
            .font(.system(size: 18, weight: .regular, design: .monospaced))
            .foregroundStyle(.white)
            .lineLimit(nil)
            .fixedSize(horizontal: false, vertical: true)
            .padding(16)
            .frame(maxWidth: 960, alignment: .leading)
            .background(Color.black.opacity(0.82))
            .allowsHitTesting(false)
    }
}
