//
//  BangumiManualAccessTokenTests.swift
//  AniTVTests
//
//  Created by Codex on 2026/12/4.
//

import Foundation
import GRDB
import SQLiteData
import XCTest
@testable import AniTV

final class BangumiManualAccessTokenTests: XCTestCase {
    private func makeServer(
        clientID: String = "test-client-id",
        clientSecret: String = "test-client-secret",
        redirectURI: String = "http://192.168.1.10:8437/oauth/bangumi",
        onManualAccessToken: @escaping @Sendable (String) async -> Result<String, Error> = { _ in .success("Tester") }
    ) -> BangumiLANOAuthServer {
        BangumiLANOAuthServer(
            config: .init(
                clientID: clientID,
                clientSecret: clientSecret,
                redirectURI: redirectURI,
                localEndpoint: "http://192.168.1.10:8437",
                port: 8437
            ),
            onStatusChange: { _ in },
            onAuthorizationCode: { _, _ in },
            onManualAccessToken: onManualAccessToken
        )
    }

    func testStartPageIncludesAccessTokenCreationLinkAndForm() async {
        let server = makeServer()
        let request = Data("GET /oauth/bangumi/start HTTP/1.1\r\nHost: 192.168.1.10:8437\r\n\r\n".utf8)
        let responseData = await server.makeResponse(for: request)
        let response = String(decoding: responseData, as: UTF8.self)

        XCTAssertTrue(response.hasPrefix("HTTP/1.1 200 OK\r\n"))
        XCTAssertTrue(response.contains("https://next.bgm.tv/demo/access-token/create"))
        XCTAssertTrue(response.contains("action=\"/oauth/bangumi/token\""))
        XCTAssertTrue(response.contains("name=\"access_token\""))
        XCTAssertTrue(response.contains("type=\"submit\""))
        XCTAssertTrue(response.contains("继续前往 Bangumi 登录"))

        let serverWithoutOAuth = makeServer(clientID: "", clientSecret: "")
        let fallbackResponseData = await serverWithoutOAuth.makeResponse(for: request)
        let fallbackResponse = String(decoding: fallbackResponseData, as: UTF8.self)

        XCTAssertTrue(fallbackResponse.hasPrefix("HTTP/1.1 200 OK\r\n"))
        XCTAssertTrue(fallbackResponse.contains("https://next.bgm.tv/demo/access-token/create"))
        XCTAssertTrue(fallbackResponse.contains("action=\"/oauth/bangumi/token\""))
        XCTAssertFalse(fallbackResponse.contains("继续前往 Bangumi 登录"))
    }

    func testHTTPRequestCompletionCheckHandlesSplitPostBody() {
        let incompleteHeaders = Data("POST /oauth/bangumi/token HTTP/1.1\r\nHost: localhost".utf8)
        XCTAssertFalse(BangumiLANOAuthServer.isCompleteHTTPRequest(incompleteHeaders))

        let body = "access_token=abc123"
        let headersOnly = Data("POST /oauth/bangumi/token HTTP/1.1\r\nContent-Length: \(body.utf8.count)\r\n\r\n".utf8)
        XCTAssertFalse(BangumiLANOAuthServer.isCompleteHTTPRequest(headersOnly))

        let partialBody = headersOnly + Data("access_token=".utf8)
        XCTAssertFalse(BangumiLANOAuthServer.isCompleteHTTPRequest(partialBody))

        let completePost = headersOnly + Data(body.utf8)
        XCTAssertTrue(BangumiLANOAuthServer.isCompleteHTTPRequest(completePost))

        let completeGet = Data("GET /oauth/bangumi/start HTTP/1.1\r\nHost: localhost\r\n\r\n".utf8)
        XCTAssertTrue(BangumiLANOAuthServer.isCompleteHTTPRequest(completeGet))
    }

    func testExtractAndNormalizeAccessToken() {
        let formBody = "foo=bar&access_token=Bearer+tok%2Ben%20123%2Fabc%3D"
        let extracted = BangumiLANOAuthServer.extractAccessToken(fromFormBody: formBody)
        XCTAssertEqual(extracted, "Bearer tok+en 123/abc=")
        XCTAssertEqual(BangumiLANOAuthServer.normalizeAccessToken("  bearer   my_secret_token \n"), "my_secret_token")

        let jsonBody = #"{"access_token":"json-token-value"}"#
        XCTAssertEqual(
            BangumiLANOAuthServer.extractAccessToken(fromFormBody: jsonBody, contentType: "application/json; charset=utf-8"),
            "json-token-value"
        )
    }

    func testPostTokenEndpointSuccessEmptyAndFailure() async {
        final class Counter: @unchecked Sendable {
            var count = 0
        }

        let counter = Counter()
        let successServer = makeServer { token in
            counter.count += 1
            XCTAssertEqual(token, "valid_token_42")
            return .success("Tester <bgm>")
        }

        let validBody = "access_token=Bearer+valid_token_42"
        let validRequest = Data("POST /oauth/bangumi/token HTTP/1.1\r\nContent-Type: application/x-www-form-urlencoded\r\nContent-Length: \(validBody.utf8.count)\r\n\r\n\(validBody)".utf8)
        let validResponse = String(decoding: await successServer.makeResponse(for: validRequest), as: UTF8.self)
        XCTAssertTrue(validResponse.hasPrefix("HTTP/1.1 200 OK\r\n"))
        XCTAssertTrue(validResponse.contains("Access Token 登录成功"))
        XCTAssertTrue(validResponse.contains("Tester &lt;bgm&gt;"))
        XCTAssertEqual(counter.count, 1)

        let emptyBody = "access_token=+++%0A"
        let emptyRequest = Data("POST /oauth/bangumi/token HTTP/1.1\r\nContent-Type: application/x-www-form-urlencoded\r\nContent-Length: \(emptyBody.utf8.count)\r\n\r\n\(emptyBody)".utf8)
        let emptyResponse = String(decoding: await successServer.makeResponse(for: emptyRequest), as: UTF8.self)
        XCTAssertTrue(emptyResponse.hasPrefix("HTTP/1.1 400 Bad Request\r\n"))
        XCTAssertTrue(emptyResponse.contains("Access Token 无效"))
        XCTAssertTrue(emptyResponse.contains("href=\"/oauth/bangumi/start\""))
        XCTAssertEqual(counter.count, 1)

        let failureServer = makeServer { _ in
            .failure(NSError(domain: "BangumiTests", code: 401, userInfo: [NSLocalizedDescriptionKey: "Token <invalid> & expired"]))
        }
        let failureResponse = String(decoding: await failureServer.makeResponse(for: validRequest), as: UTF8.self)
        XCTAssertTrue(failureResponse.hasPrefix("HTTP/1.1 400 Bad Request\r\n"))
        XCTAssertTrue(failureResponse.contains("Access Token 登录失败"))
        XCTAssertTrue(failureResponse.contains("Token &lt;invalid&gt; &amp; expired"))
        XCTAssertTrue(failureResponse.contains("href=\"/oauth/bangumi/start\""))
    }

    @MainActor
    func testManualAccessTokenLoginBypassesAndBlocksOAuthRefresh() async throws {
        let database = try AniTVDatabase.makeInMemoryDatabase()

        // Seed an existing OAuth profile with a refresh token and unblock refresh.
        _ = try await AniTVDatabase.upsertCurrentUserProfile(
            bgmUserID: 1001,
            username: "old_oauth_user",
            nickname: "Old OAuth",
            avatar: nil,
            accessToken: "old_oauth_access",
            refreshToken: "old_oauth_refresh",
            tokenType: "Bearer",
            expiresAt: Date().addingTimeInterval(60),
            in: database
        )
        try await AniTVDatabase.setBangumiOAuthRefreshBlocked(false, in: database)

        let expiringOAuthProfile = try await AniTVDatabase.currentUserProfile(in: database)!
        XCTAssertTrue(
            BangumiOAuthManager.shouldAttemptAutomaticRefresh(
                for: expiringOAuthProfile,
                isRefreshBlocked: false,
                refreshWindow: 3 * 24 * 60 * 60,
                now: Date()
            )
        )

        let manager = BangumiOAuthManager(autoStartLANServer: false)
        manager.configure(database: database)
        manager.refreshToken = "stale_published_refresh"

        let session = try await manager.loginWithManualAccessToken("Bearer  manual_pat_999  ") { token in
            XCTAssertEqual(token, "manual_pat_999")
            return BangumiCurrentUser(
                id: 2026,
                username: "manual_user",
                nickname: "Manual User",
                avatar: BangumiCurrentUserAvatar(large: "https://example.com/avatar.png", medium: nil, small: nil)
            )
        }

        XCTAssertEqual(session.bgmUserID, 2026)
        XCTAssertEqual(session.accessToken, "manual_pat_999")
        XCTAssertNil(session.refreshToken)
        XCTAssertNil(session.redirectURI)
        XCTAssertFalse(session.supportsAutoRefresh)
        XCTAssertEqual(manager.accessToken, "manual_pat_999")
        XCTAssertEqual(manager.refreshToken, "")
        XCTAssertEqual(manager.authenticatedSession, session)
        XCTAssertEqual(manager.statusMessage, "Bangumi Access Token 登录成功。")

        let persisted = try await AniTVDatabase.currentUserProfile(in: database)
        XCTAssertNotNil(persisted)
        XCTAssertEqual(persisted?.bgmUserID, 2026)
        XCTAssertEqual(persisted?.accessToken, "manual_pat_999")
        XCTAssertNil(persisted?.refreshToken)
        XCTAssertEqual(persisted?.isAuthenticated, true)

        let isRefreshBlocked = try await AniTVDatabase.isBangumiOAuthRefreshBlocked(in: database)
        XCTAssertTrue(isRefreshBlocked)

        if let persisted {
            XCTAssertFalse(
                BangumiOAuthManager.shouldAttemptAutomaticRefresh(
                    for: persisted,
                    isRefreshBlocked: isRefreshBlocked,
                    refreshWindow: .greatestFiniteMagnitude,
                    now: Date.distantFuture
                )
            )
        }

        // Calling refreshAccessTokenIfNeeded even with an infinite window and future `now` must not touch the manual token.
        await manager.refreshAccessTokenIfNeeded(
            in: database,
            refreshWindow: .greatestFiniteMagnitude,
            now: Date.distantFuture
        )
        let afterRefresh = try await AniTVDatabase.currentUserProfile(in: database)
        XCTAssertEqual(afterRefresh?.accessToken, "manual_pat_999")
        XCTAssertNil(afterRefresh?.refreshToken)
        XCTAssertEqual(manager.statusMessage, "Bangumi Access Token 登录成功。")
    }

    func testOptionalAuthHeadersReflectLoginState() async throws {
        let database = try AniTVDatabase.makeInMemoryDatabase()

        try await withDependencies {
            $0.defaultDatabase = database
        } operation: {
            let repo = BangumiRepository()

            // Empty database -> no Authorization header
            let emptyHeaders = await repo.optionalAuthHeaders()
            XCTAssertEqual(emptyHeaders, [:])

            // Guest profile -> no Authorization header
            _ = try await AniTVDatabase.insertGuestUserProfile(in: database)
            let guestHeaders = await repo.optionalAuthHeaders()
            XCTAssertEqual(guestHeaders, [:])

            // Expired profile -> no Authorization header
            _ = try await AniTVDatabase.upsertCurrentUserProfile(
                bgmUserID: 99,
                username: "expired",
                nickname: "Expired",
                avatar: nil,
                accessToken: "expired_token",
                refreshToken: nil,
                tokenType: "Bearer",
                expiresAt: Date().addingTimeInterval(-60),
                in: database
            )
            let expiredHeaders = await repo.optionalAuthHeaders()
            XCTAssertEqual(expiredHeaders, [:])

            // Authenticated profile -> Authorization Bearer header attached
            _ = try await AniTVDatabase.upsertCurrentUserProfile(
                bgmUserID: 100,
                username: "authed",
                nickname: "Authed",
                avatar: nil,
                accessToken: "detail_token_123",
                refreshToken: nil,
                tokenType: "Bearer",
                expiresAt: BangumiOAuthManager.manualAccessTokenExpiresAt,
                in: database
            )
            let authedHeaders = await repo.optionalAuthHeaders()
            XCTAssertEqual(authedHeaders, ["Authorization": "Bearer detail_token_123"])
        }
    }
}
