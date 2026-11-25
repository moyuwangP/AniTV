//
//  SearchHistoryTable.swift
//  AniTV
//
//  Created by Codex on 2026/11/25.
//

import Foundation
import GRDB
import SQLiteData

extension AniTVDatabase {
    nonisolated static let searchHistorySchema = """
    CREATE TABLE "search_history" (
      "id" INTEGER PRIMARY KEY AUTOINCREMENT,
      "keyword" TEXT NOT NULL UNIQUE,
      "searched_at" REAL NOT NULL
    ) STRICT
    """

    nonisolated static func registerSearchHistoryMigrations(in migrator: inout DatabaseMigrator) {
        migrator.registerMigration("Create search_history table") { db in
            try #sql(
                """
                CREATE TABLE "search_history" (
                  "id" INTEGER PRIMARY KEY AUTOINCREMENT,
                  "keyword" TEXT NOT NULL UNIQUE,
                  "searched_at" REAL NOT NULL
                ) STRICT
                """
            )
            .execute(db)
        }
        migrator.registerMigration("Create search_history searched_at index") { db in
            try #sql(
                """
                CREATE INDEX IF NOT EXISTS "search_history_searched_at_idx"
                ON "search_history" ("searched_at" DESC, "id" DESC)
                """
            )
            .execute(db)
        }
    }

    nonisolated static func fetchSearchHistory(
        limit: Int = 30,
        in database: any DatabaseWriter
    ) async throws -> [String] {
        let resolvedLimit = max(1, limit)
        return try await database.read { db in
            try String.fetchAll(
                db,
                sql: """
                SELECT "keyword"
                FROM "search_history"
                WHERE trim("keyword") != ''
                ORDER BY "searched_at" DESC, "id" DESC
                LIMIT ?
                """,
                arguments: [resolvedLimit]
            )
        }
    }

    nonisolated static func recordSearchHistory(
        _ keyword: String,
        searchedAt: Date = Date(),
        maxEntries: Int = 30,
        in database: any DatabaseWriter
    ) async throws {
        let normalized = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalized.isEmpty else { return }

        let resolvedMaxEntries = max(1, maxEntries)
        let timestamp = searchedAt.timeIntervalSince1970

        try await database.write { db in
            try db.execute(
                sql: """
                INSERT INTO "search_history" ("keyword", "searched_at")
                VALUES (?, ?)
                ON CONFLICT("keyword") DO UPDATE SET
                  "searched_at" = excluded."searched_at"
                """,
                arguments: [normalized, timestamp]
            )

            try db.execute(
                sql: """
                DELETE FROM "search_history"
                WHERE "id" NOT IN (
                  SELECT "id"
                  FROM "search_history"
                  ORDER BY "searched_at" DESC, "id" DESC
                  LIMIT ?
                )
                """,
                arguments: [resolvedMaxEntries]
            )
        }
    }

    nonisolated static func deleteSearchHistory(
        _ keyword: String,
        in database: any DatabaseWriter
    ) async throws {
        let normalized = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalized.isEmpty else { return }

        try await database.write { db in
            try db.execute(
                sql: """
                DELETE FROM "search_history"
                WHERE "keyword" = ?
                """,
                arguments: [normalized]
            )
        }
    }

    nonisolated static func clearSearchHistory(
        in database: any DatabaseWriter
    ) async throws {
        try await database.write { db in
            try db.execute(sql: #"DELETE FROM "search_history""#)
        }
    }
}
