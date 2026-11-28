//
//  AniTVDatabase+SystemSettings.swift
//  AniTV
//
//  Created by Codex on 2026/5/3.
//

import Foundation
import GRDB
import SQLiteData

enum SkipOPEDMode: String, CaseIterable, Identifiable, Sendable {
    case prompt = "prompt"
    case auto = "auto"
    case off = "off"

    var id: String { rawValue }

    var displayTitle: String {
        switch self {
        case .prompt:
            return "提示跳过"
        case .auto:
            return "自动跳过"
        case .off:
            return "关闭"
        }
    }
}

enum SkipOPEDEndOffset: Int, CaseIterable, Identifiable, Sendable {
    case toEnd = 0
    case before3Seconds = 3
    case before5Seconds = 5

    var id: Int { rawValue }

    var displayTitle: String {
        switch self {
        case .toEnd:
            return "跳到结束"
        case .before3Seconds:
            return "结束前 3 秒"
        case .before5Seconds:
            return "结束前 5 秒"
        }
    }
}

enum DanmakuServerProvider: String, CaseIterable, Identifiable, Sendable {
    case dandanplay = "dandanplay"
    case custom = "custom"

    var id: String { rawValue }

    var displayTitle: String {
        switch self {
        case .dandanplay:
            return "弹弹 play"
        case .custom:
            return "自建弹幕服务器"
        }
    }
}

extension AniTVDatabase {
    nonisolated static let playbackCompletionThresholdSettingKey = "player.playback_completion_threshold"
    nonisolated static let defaultPlaybackCompletionThreshold = 0.9
    nonisolated static let autoPlayNextSettingKey = "player.auto_play_next"
    nonisolated static let defaultAutoPlayNext = true
    nonisolated static let skipOPEDModeSettingKey = "player.skip_oped_mode"
    nonisolated static let defaultSkipOPEDMode: SkipOPEDMode = .prompt
    nonisolated static let skipOPEDEndOffsetSecondsSettingKey = "player.skip_oped_end_offset_seconds"
    nonisolated static let defaultSkipOPEDEndOffset: SkipOPEDEndOffset = .before3Seconds
    nonisolated static let fallbackOPSkipSecondsSettingKey = "player.fallback_op_skip_seconds"
    nonisolated static let defaultFallbackOPSkipSeconds = 85
    nonisolated static let rememberDanmakuStateSettingKey = "player.remember_danmaku_state"
    nonisolated static let defaultRememberDanmakuState = true
    nonisolated static let lastDanmakuEnabledSettingKey = "player.last_danmaku_enabled"
    nonisolated static let defaultLastDanmakuEnabled = true
    nonisolated static let danmakuDisplayAreaSettingKey = "player.danmaku_display_area"
    nonisolated static let defaultDanmakuDisplayArea = 1.0
    nonisolated static let danmakuServerProviderSettingKey = "danmaku.server_provider"
    nonisolated static let defaultDanmakuServerProvider: DanmakuServerProvider = .dandanplay
    nonisolated static let danmuApiBaseURLSettingKey = "danmaku.danmu_api_base_url"
    nonisolated static let defaultDanmuApiBaseURL = ""
    nonisolated static let danmuApiTokenSettingKey = "danmaku.danmu_api_token"
    nonisolated static let defaultDanmuApiToken = ""
    nonisolated static let playbackSearchConcurrencySettingKey = "media_source.search_concurrency"
    nonisolated static let defaultPlaybackSearchConcurrency = 5
    nonisolated static let mediaSourceOrderSettingKey = "media_source.custom_order"
    nonisolated static let bangumiOAuthRedirectURISettingKey = "bangumi_oauth_redirect_uri"
    nonisolated static let bangumiOAuthRefreshBlockedSettingKey = "bangumi_oauth_refresh_blocked"
    nonisolated static let nsfwDisplayModeSettingKey = "profile.nsfw_display_mode"
    nonisolated static let defaultNSFWDisplayMode: NSFWDisplayMode = .off

    nonisolated static let systemSettingsSchema = """
    CREATE TABLE "system_settings" (
      "key" TEXT PRIMARY KEY NOT NULL,
      "value" TEXT NOT NULL,
      "value_type" TEXT NOT NULL DEFAULT 'string',
      "created_at" TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
      "updated_at" TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
    ) STRICT
    """

    nonisolated static func registerSystemSettingsMigrations(in migrator: inout DatabaseMigrator) {
        migrator.registerMigration("Create system_settings table") { db in
            try #sql(
                """
                CREATE TABLE "system_settings" (
                  "key" TEXT PRIMARY KEY NOT NULL,
                  "value" TEXT NOT NULL,
                  "value_type" TEXT NOT NULL DEFAULT 'string',
                  "created_at" TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
                  "updated_at" TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
                ) STRICT
                """
            )
            .execute(db)
        }
        migrator.registerMigration("Seed playback completion threshold setting") { db in
            try upsertSystemSetting(
                key: playbackCompletionThresholdSettingKey,
                value: String(defaultPlaybackCompletionThreshold),
                valueType: "double",
                in: db
            )
        }
        migrator.registerMigration("Seed playback search concurrency setting") { db in
            try upsertSystemSetting(
                key: playbackSearchConcurrencySettingKey,
                value: String(defaultPlaybackSearchConcurrency),
                valueType: "integer",
                in: db
            )
        }
        migrator.registerMigration("Seed auto play next setting") { db in
            try upsertSystemSetting(
                key: autoPlayNextSettingKey,
                value: defaultAutoPlayNext ? "1" : "0",
                valueType: "boolean",
                in: db
            )
        }
        migrator.registerMigration("Seed remember danmaku state setting") { db in
            try upsertSystemSetting(
                key: rememberDanmakuStateSettingKey,
                value: defaultRememberDanmakuState ? "1" : "0",
                valueType: "boolean",
                in: db
            )
        }
        migrator.registerMigration("Seed last danmaku enabled setting") { db in
            try upsertSystemSetting(
                key: lastDanmakuEnabledSettingKey,
                value: defaultLastDanmakuEnabled ? "1" : "0",
                valueType: "boolean",
                in: db
            )
        }
        migrator.registerMigration("Seed NSFW display mode setting") { db in
            try upsertSystemSetting(
                key: nsfwDisplayModeSettingKey,
                value: defaultNSFWDisplayMode.rawValue,
                valueType: "string",
                in: db
            )
        }
        migrator.registerMigration("Seed danmaku display area setting") { db in
            try upsertSystemSetting(
                key: danmakuDisplayAreaSettingKey,
                value: String(defaultDanmakuDisplayArea),
                valueType: "double",
                in: db
            )
        }
        migrator.registerMigration("Seed default media source setting") { _ in
        }
        migrator.registerMigration("Seed media source custom order setting") { db in
            try upsertSystemSetting(
                key: mediaSourceOrderSettingKey,
                value: "[]",
                valueType: "json",
                in: db
            )
        }
        migrator.registerMigration("Seed skip OP/ED settings") { db in
            try upsertSystemSetting(
                key: skipOPEDModeSettingKey,
                value: defaultSkipOPEDMode.rawValue,
                valueType: "string",
                in: db
            )
            try upsertSystemSetting(
                key: fallbackOPSkipSecondsSettingKey,
                value: String(defaultFallbackOPSkipSeconds),
                valueType: "integer",
                in: db
            )
        }
        migrator.registerMigration("Seed danmu_api settings") { db in
            try upsertSystemSetting(
                key: danmuApiBaseURLSettingKey,
                value: defaultDanmuApiBaseURL,
                valueType: "string",
                in: db
            )
            try upsertSystemSetting(
                key: danmuApiTokenSettingKey,
                value: defaultDanmuApiToken,
                valueType: "string",
                in: db
            )
        }
        migrator.registerMigration("Populate default danmu_api endpoint if empty") { db in
            let existing = try String.fetchOne(
                db,
                sql: "SELECT \"value\" FROM \"system_settings\" WHERE \"key\" = ? LIMIT 1",
                arguments: [danmuApiBaseURLSettingKey]
            )
            if existing == nil {
                try upsertSystemSetting(
                    key: danmuApiBaseURLSettingKey,
                    value: defaultDanmuApiBaseURL,
                    valueType: "string",
                    in: db
                )
                try upsertSystemSetting(
                    key: danmuApiTokenSettingKey,
                    value: defaultDanmuApiToken,
                    valueType: "string",
                    in: db
                )
            }
        }
        migrator.registerMigration("Seed danmaku server provider setting") { db in
            let existingURL = try String.fetchOne(
                db,
                sql: "SELECT \"value\" FROM \"system_settings\" WHERE \"key\" = ? LIMIT 1",
                arguments: [danmuApiBaseURLSettingKey]
            )?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let initialProvider: DanmakuServerProvider = existingURL.isEmpty ? .dandanplay : .custom
            try upsertSystemSetting(
                key: danmakuServerProviderSettingKey,
                value: initialProvider.rawValue,
                valueType: "string",
                in: db
            )
        }
        migrator.registerMigration("Seed skip OP/ED end offset setting") { db in
            try upsertSystemSetting(
                key: skipOPEDEndOffsetSecondsSettingKey,
                value: String(defaultSkipOPEDEndOffset.rawValue),
                valueType: "integer",
                in: db
            )
        }
    }

    nonisolated static func systemSettingValue(
        forKey key: String,
        in database: any DatabaseWriter
    ) async throws -> String? {
        try await database.read { db in
            try #sql(
                """
                SELECT "value"
                FROM "system_settings"
                WHERE "key" = \(bind: key)
                LIMIT 1
                """,
                as: String.self
            )
            .fetchOne(db)
        }
    }

    nonisolated static func upsertSystemSetting(
        key: String,
        value: String,
        valueType: String,
        in db: Database
    ) throws {
        try db.execute(
            sql: """
            INSERT INTO "system_settings" ("key", "value", "value_type", "created_at", "updated_at")
            VALUES (?, ?, ?, CURRENT_TIMESTAMP, CURRENT_TIMESTAMP)
            ON CONFLICT("key") DO UPDATE SET
              "value" = excluded."value",
              "value_type" = excluded."value_type",
              "updated_at" = CURRENT_TIMESTAMP
            """,
            arguments: [key, value, valueType]
        )
    }

    nonisolated static func playbackCompletionThreshold(
        in database: any DatabaseWriter
    ) async throws -> Double {
        let value = try await systemSettingValue(
            forKey: playbackCompletionThresholdSettingKey,
            in: database
        )
        guard let value, let threshold = Double(value), threshold > 0, threshold <= 1 else {
            return defaultPlaybackCompletionThreshold
        }
        return threshold
    }

    nonisolated static func setPlaybackCompletionThreshold(
        _ threshold: Double,
        in database: any DatabaseWriter
    ) async throws {
        try await database.write { db in
            try upsertSystemSetting(
                key: playbackCompletionThresholdSettingKey,
                value: String(threshold),
                valueType: "double",
                in: db
            )
        }
    }

    nonisolated static func playbackSearchConcurrency(
        in database: any DatabaseWriter
    ) async throws -> Int {
        let value = try await systemSettingValue(
            forKey: playbackSearchConcurrencySettingKey,
            in: database
        )
        guard let value, let concurrency = Int(value), concurrency > 0 else {
            return defaultPlaybackSearchConcurrency
        }
        return concurrency
    }

    nonisolated static func setPlaybackSearchConcurrency(
        _ concurrency: Int,
        in database: any DatabaseWriter
    ) async throws {
        try await database.write { db in
            try upsertSystemSetting(
                key: playbackSearchConcurrencySettingKey,
                value: String(concurrency),
                valueType: "integer",
                in: db
            )
        }
    }

    nonisolated static func isAutoPlayNextEnabled(
        in database: any DatabaseWriter
    ) async throws -> Bool {
        let value = try await systemSettingValue(
            forKey: autoPlayNextSettingKey,
            in: database
        )
        guard let value else { return defaultAutoPlayNext }
        return value == "1"
    }

    nonisolated static func setAutoPlayNextEnabled(
        _ enabled: Bool,
        in database: any DatabaseWriter
    ) async throws {
        try await database.write { db in
            try upsertSystemSetting(
                key: autoPlayNextSettingKey,
                value: enabled ? "1" : "0",
                valueType: "boolean",
                in: db
            )
        }
    }

    nonisolated static func isRememberDanmakuStateEnabled(
        in database: any DatabaseWriter
    ) async throws -> Bool {
        let value = try await systemSettingValue(
            forKey: rememberDanmakuStateSettingKey,
            in: database
        )
        guard let value else { return defaultRememberDanmakuState }
        return value == "1"
    }

    nonisolated static func setRememberDanmakuStateEnabled(
        _ enabled: Bool,
        in database: any DatabaseWriter
    ) async throws {
        UserDefaults.standard.set(enabled, forKey: rememberDanmakuStateSettingKey)
        try await database.write { db in
            try upsertSystemSetting(
                key: rememberDanmakuStateSettingKey,
                value: enabled ? "1" : "0",
                valueType: "boolean",
                in: db
            )
        }
    }

    nonisolated static func isLastDanmakuEnabled(
        in database: any DatabaseWriter
    ) async throws -> Bool {
        let value = try await systemSettingValue(
            forKey: lastDanmakuEnabledSettingKey,
            in: database
        )
        guard let value else { return defaultLastDanmakuEnabled }
        return value == "1"
    }

    nonisolated static func setLastDanmakuEnabled(
        _ enabled: Bool,
        in database: any DatabaseWriter
    ) async throws {
        UserDefaults.standard.set(enabled, forKey: lastDanmakuEnabledSettingKey)
        try await database.write { db in
            try upsertSystemSetting(
                key: lastDanmakuEnabledSettingKey,
                value: enabled ? "1" : "0",
                valueType: "boolean",
                in: db
            )
        }
    }

    nonisolated static func resolvedInitialDanmakuEnabled() -> Bool {
        let shouldRemember: Bool
        if let stored = UserDefaults.standard.object(forKey: rememberDanmakuStateSettingKey) as? Bool {
            shouldRemember = stored
        } else {
            shouldRemember = defaultRememberDanmakuState
        }

        guard shouldRemember else { return true }

        if let storedState = UserDefaults.standard.object(forKey: lastDanmakuEnabledSettingKey) as? Bool {
            return storedState
        }
        return defaultLastDanmakuEnabled
    }

    nonisolated static func persistDanmakuStateIfRememberEnabled(
        _ enabled: Bool,
        in database: (any DatabaseWriter)?
    ) {
        let shouldRemember: Bool
        if let stored = UserDefaults.standard.object(forKey: rememberDanmakuStateSettingKey) as? Bool {
            shouldRemember = stored
        } else {
            shouldRemember = defaultRememberDanmakuState
        }

        guard shouldRemember else { return }

        UserDefaults.standard.set(enabled, forKey: lastDanmakuEnabledSettingKey)
        if let database {
            Task {
                try? await setLastDanmakuEnabled(enabled, in: database)
            }
        }
    }

    nonisolated static func danmakuDisplayArea(
        in database: any DatabaseWriter
    ) async throws -> Double {
        let value = try await systemSettingValue(
            forKey: danmakuDisplayAreaSettingKey,
            in: database
        )
        guard let value, let area = Double(value), area >= 0.1, area <= 1.0 else {
            return defaultDanmakuDisplayArea
        }
        return area
    }

    nonisolated static func setDanmakuDisplayArea(
        _ area: Double,
        in database: any DatabaseWriter
    ) async throws {
        let clamped = min(max(area, 0.125), 1.0)
        UserDefaults.standard.set(clamped, forKey: danmakuDisplayAreaSettingKey)
        try await database.write { db in
            try upsertSystemSetting(
                key: danmakuDisplayAreaSettingKey,
                value: String(clamped),
                valueType: "double",
                in: db
            )
        }
    }

    nonisolated static func resolvedInitialDanmakuDisplayArea() -> CGFloat {
        if let stored = UserDefaults.standard.object(forKey: danmakuDisplayAreaSettingKey) as? Double,
           stored >= 0.1, stored <= 1.0 {
            return CGFloat(stored)
        }
        return CGFloat(defaultDanmakuDisplayArea)
    }

    nonisolated static func persistDanmakuDisplayArea(
        _ area: CGFloat,
        in database: (any DatabaseWriter)?
    ) {
        let clamped = min(max(Double(area), 0.125), 1.0)
        UserDefaults.standard.set(clamped, forKey: danmakuDisplayAreaSettingKey)
        if let database {
            Task {
                try? await setDanmakuDisplayArea(clamped, in: database)
            }
        }
    }

    nonisolated static func syncDanmakuSettingsToUserDefaults(
        in database: any DatabaseWriter
    ) async {
        do {
            let remember = try await isRememberDanmakuStateEnabled(in: database)
            let lastEnabled = try await isLastDanmakuEnabled(in: database)
            let displayArea = try await danmakuDisplayArea(in: database)
            let provider = try await danmakuServerProvider(in: database)
            let baseURL = try await danmuApiBaseURL(in: database)
            let token = try await danmuApiToken(in: database)
            UserDefaults.standard.set(remember, forKey: rememberDanmakuStateSettingKey)
            UserDefaults.standard.set(lastEnabled, forKey: lastDanmakuEnabledSettingKey)
            UserDefaults.standard.set(displayArea, forKey: danmakuDisplayAreaSettingKey)
            UserDefaults.standard.set(provider.rawValue, forKey: danmakuServerProviderSettingKey)
            UserDefaults.standard.set(baseURL, forKey: danmuApiBaseURLSettingKey)
            UserDefaults.standard.set(token, forKey: danmuApiTokenSettingKey)
        } catch {
            print("[SystemSettingsTable] Failed to sync danmaku settings to UserDefaults: \(error)")
        }
    }

    nonisolated static func danmakuServerProvider(
        in database: any DatabaseWriter
    ) async throws -> DanmakuServerProvider {
        if let value = try await systemSettingValue(
            forKey: danmakuServerProviderSettingKey,
            in: database
        ),
           let provider = DanmakuServerProvider(rawValue: value) {
            return provider
        }
        let storedURL = try await danmuApiBaseURL(in: database)
        return storedURL.isEmpty ? .dandanplay : .custom
    }

    nonisolated static func setDanmakuServerProvider(
        _ provider: DanmakuServerProvider,
        in database: any DatabaseWriter
    ) async throws {
        UserDefaults.standard.set(provider.rawValue, forKey: danmakuServerProviderSettingKey)
        try await database.write { db in
            try upsertSystemSetting(
                key: danmakuServerProviderSettingKey,
                value: provider.rawValue,
                valueType: "string",
                in: db
            )
        }
    }

    nonisolated static func resolvedDanmakuServerProvider() -> DanmakuServerProvider {
        if let stored = UserDefaults.standard.string(forKey: danmakuServerProviderSettingKey),
           let provider = DanmakuServerProvider(rawValue: stored) {
            return provider
        }
        return resolvedDanmuApiBaseURL().isEmpty ? .dandanplay : .custom
    }

    nonisolated static func danmuApiBaseURL(
        in database: any DatabaseWriter
    ) async throws -> String {
        let value = try await systemSettingValue(
            forKey: danmuApiBaseURLSettingKey,
            in: database
        )?
        .trimmingCharacters(in: .whitespacesAndNewlines)
        return value ?? defaultDanmuApiBaseURL
    }

    nonisolated static func setDanmuApiBaseURL(
        _ baseURL: String,
        in database: any DatabaseWriter
    ) async throws {
        let normalized = baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        UserDefaults.standard.set(normalized, forKey: danmuApiBaseURLSettingKey)
        try await database.write { db in
            try upsertSystemSetting(
                key: danmuApiBaseURLSettingKey,
                value: normalized,
                valueType: "string",
                in: db
            )
        }
    }

    nonisolated static func danmuApiToken(
        in database: any DatabaseWriter
    ) async throws -> String {
        let value = try await systemSettingValue(
            forKey: danmuApiTokenSettingKey,
            in: database
        )?
        .trimmingCharacters(in: .whitespacesAndNewlines)
        return value ?? defaultDanmuApiToken
    }

    nonisolated static func setDanmuApiToken(
        _ token: String,
        in database: any DatabaseWriter
    ) async throws {
        let normalized = token.trimmingCharacters(in: .whitespacesAndNewlines)
        UserDefaults.standard.set(normalized, forKey: danmuApiTokenSettingKey)
        try await database.write { db in
            try upsertSystemSetting(
                key: danmuApiTokenSettingKey,
                value: normalized,
                valueType: "string",
                in: db
            )
        }
    }

    nonisolated static func resolvedDanmuApiBaseURL() -> String {
        let stored = UserDefaults.standard.string(forKey: danmuApiBaseURLSettingKey)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return stored ?? defaultDanmuApiBaseURL
    }

    nonisolated static func resolvedDanmuApiToken() -> String {
        if let stored = UserDefaults.standard.string(forKey: danmuApiTokenSettingKey) {
            return stored.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return defaultDanmuApiToken
    }

    nonisolated static func mediaSourceOrder(
        in database: any DatabaseWriter
    ) async throws -> [String] {
        guard let raw = try await systemSettingValue(
            forKey: mediaSourceOrderSettingKey,
            in: database
        ),
        let data = raw.data(using: .utf8),
        let names = try? JSONDecoder().decode([String].self, from: data) else {
            return []
        }

        var seen = Set<String>()
        var normalized: [String] = []
        for name in names {
            let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, seen.insert(trimmed).inserted else { continue }
            normalized.append(trimmed)
        }
        return normalized
    }

    nonisolated static func setMediaSourceOrder(
        _ order: [String],
        in database: any DatabaseWriter
    ) async throws {
        var seen = Set<String>()
        var normalized: [String] = []
        for name in order {
            let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, seen.insert(trimmed).inserted else { continue }
            normalized.append(trimmed)
        }

        let data = try JSONEncoder().encode(normalized)
        let json = String(data: data, encoding: .utf8) ?? "[]"
        try await database.write { db in
            try upsertSystemSetting(
                key: mediaSourceOrderSettingKey,
                value: json,
                valueType: "json",
                in: db
            )
        }
    }

    nonisolated static func skipOPEDMode(
        in database: any DatabaseWriter
    ) async throws -> SkipOPEDMode {
        let value = try await systemSettingValue(
            forKey: skipOPEDModeSettingKey,
            in: database
        )
        guard let value, let mode = SkipOPEDMode(rawValue: value) else {
            return defaultSkipOPEDMode
        }
        return mode
    }

    nonisolated static func setSkipOPEDMode(
        _ mode: SkipOPEDMode,
        in database: any DatabaseWriter
    ) async throws {
        UserDefaults.standard.set(mode.rawValue, forKey: skipOPEDModeSettingKey)
        try await database.write { db in
            try upsertSystemSetting(
                key: skipOPEDModeSettingKey,
                value: mode.rawValue,
                valueType: "string",
                in: db
            )
        }
    }

    nonisolated static func skipOPEDEndOffset(
        in database: any DatabaseWriter
    ) async throws -> SkipOPEDEndOffset {
        let value = try await systemSettingValue(
            forKey: skipOPEDEndOffsetSecondsSettingKey,
            in: database
        )
        guard let value,
              let raw = Int(value),
              let offset = SkipOPEDEndOffset(rawValue: raw) else {
            return defaultSkipOPEDEndOffset
        }
        return offset
    }

    nonisolated static func setSkipOPEDEndOffset(
        _ offset: SkipOPEDEndOffset,
        in database: any DatabaseWriter
    ) async throws {
        UserDefaults.standard.set(offset.rawValue, forKey: skipOPEDEndOffsetSecondsSettingKey)
        try await database.write { db in
            try upsertSystemSetting(
                key: skipOPEDEndOffsetSecondsSettingKey,
                value: String(offset.rawValue),
                valueType: "integer",
                in: db
            )
        }
    }

    nonisolated static func fallbackOPSkipSeconds(
        in database: any DatabaseWriter
    ) async throws -> Int {
        let value = try await systemSettingValue(
            forKey: fallbackOPSkipSecondsSettingKey,
            in: database
        )
        guard let value, let seconds = Int(value), seconds >= 30, seconds <= 240 else {
            return defaultFallbackOPSkipSeconds
        }
        return seconds
    }

    nonisolated static func setFallbackOPSkipSeconds(
        _ seconds: Int,
        in database: any DatabaseWriter
    ) async throws {
        let clamped = min(max(seconds, 30), 240)
        UserDefaults.standard.set(clamped, forKey: fallbackOPSkipSecondsSettingKey)
        try await database.write { db in
            try upsertSystemSetting(
                key: fallbackOPSkipSecondsSettingKey,
                value: String(clamped),
                valueType: "integer",
                in: db
            )
        }
    }

    nonisolated static func bangumiOAuthRedirectURI(
        in database: any DatabaseWriter
    ) async throws -> String? {
        let value = try await systemSettingValue(
            forKey: bangumiOAuthRedirectURISettingKey,
            in: database
        )?
        .trimmingCharacters(in: .whitespacesAndNewlines)

        guard let value, !value.isEmpty else { return nil }
        return value
    }

    nonisolated static func setBangumiOAuthRedirectURI(
        _ redirectURI: String,
        in database: any DatabaseWriter
    ) async throws {
        let normalizedRedirectURI = redirectURI.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalizedRedirectURI.isEmpty else { return }

        try await database.write { db in
            try upsertSystemSetting(
                key: bangumiOAuthRedirectURISettingKey,
                value: normalizedRedirectURI,
                valueType: "string",
                in: db
            )
        }
    }

    nonisolated static func isBangumiOAuthRefreshBlocked(
        in database: any DatabaseWriter
    ) async throws -> Bool {
        let value = try await systemSettingValue(
            forKey: bangumiOAuthRefreshBlockedSettingKey,
            in: database
        )
        return value == "1"
    }

    nonisolated static func setBangumiOAuthRefreshBlocked(
        _ isBlocked: Bool,
        in database: any DatabaseWriter
    ) async throws {
        try await database.write { db in
            try upsertSystemSetting(
                key: bangumiOAuthRefreshBlockedSettingKey,
                value: isBlocked ? "1" : "0",
                valueType: "boolean",
                in: db
            )
        }
    }

    nonisolated static func nsfwDisplayMode(
        in database: any DatabaseWriter
    ) async throws -> NSFWDisplayMode {
        let value = try await systemSettingValue(
            forKey: nsfwDisplayModeSettingKey,
            in: database
        )
        guard let value, let mode = NSFWDisplayMode(rawValue: value) else {
            return defaultNSFWDisplayMode
        }
        return mode
    }

    nonisolated static func setNSFWDisplayMode(
        _ mode: NSFWDisplayMode,
        in database: any DatabaseWriter
    ) async throws {
        try await database.write { db in
            try upsertSystemSetting(
                key: nsfwDisplayModeSettingKey,
                value: mode.rawValue,
                valueType: "string",
                in: db
            )
        }
        await MainActor.run {
            NotificationCenter.default.post(name: .nsfwDisplayModeDidChange, object: mode)
        }
    }
}
