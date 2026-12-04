//
//  BangumiLANOAuthServer.swift
//  AniTV
//
//  Created by Codex on 2026/5/3.
//

import Foundation
import Network

final class BangumiLANOAuthServer: NSObject {
    struct Config {
        let clientID: String
        let clientSecret: String
        let redirectURI: String
        let localEndpoint: String
        let port: UInt16
    }

    private let config: Config
    private let queue = DispatchQueue(label: "xyz.moyuwang.AniTV.lan-oauth")
    private let onStatusChange: @Sendable (String) -> Void
    private let onAuthorizationCode: @Sendable (String, String) -> Void
    private let onManualAccessToken: @Sendable (String) async -> Result<String, Error>

    private var listener: NWListener?
    private var pendingSessions: [String: PendingSession] = [:]
    private let stateLock = NSLock()
    private var _isRunning = false

    private static let pendingSessionTTL: TimeInterval = 15 * 60
    private static let maxPendingSessions = 20
    private static let maxRequestBytes = 64 * 1024
    private static let headerTerminator = Data("\r\n\r\n".utf8)
    private static let bangumiTokenCreateURL = "https://next.bgm.tv/demo/access-token/create"

    private struct PendingSession {
        let sessionID: String
        let nonce: String
        let state: String
        let createdAt: Date
    }

    var isRunning: Bool {
        stateLock.withLock { _isRunning }
    }

    var localEndpoint: String {
        config.localEndpoint
    }

    var redirectURI: String {
        config.redirectURI
    }

    init(
        config: Config,
        onStatusChange: @escaping @Sendable (String) -> Void,
        onAuthorizationCode: @escaping @Sendable (String, String) -> Void,
        onManualAccessToken: @escaping @Sendable (String) async -> Result<String, Error> = { _ in
            .failure(NSError(domain: "BangumiLANOAuthServer", code: -1, userInfo: [NSLocalizedDescriptionKey: "未配置 Access Token 登录处理器。"]))
        }
    ) {
        self.config = config
        self.onStatusChange = onStatusChange
        self.onAuthorizationCode = onAuthorizationCode
        self.onManualAccessToken = onManualAccessToken
        super.init()
    }

    func start() {
        queue.async { [weak self] in
            self?.startOnQueue()
        }
    }

    func stop() {
        queue.async { [weak self] in
            guard let self else { return }
            self.listener?.stateUpdateHandler = nil
            self.listener?.newConnectionHandler = nil
            self.listener?.cancel()
            self.listener = nil
            self.setRunning(false)
        }
    }

    private func setRunning(_ running: Bool) {
        stateLock.withLock { _isRunning = running }
    }

    private func startOnQueue() {
        listener?.stateUpdateHandler = nil
        listener?.newConnectionHandler = nil
        listener?.cancel()
        listener = nil

        do {
            let parameters = NWParameters.tcp
            parameters.allowLocalEndpointReuse = true
            let listener = try NWListener(using: parameters, on: NWEndpoint.Port(integerLiteral: config.port))
            self.listener = listener

            listener.stateUpdateHandler = { [weak self] state in
                guard let self else { return }
                switch state {
                case .ready:
                    self.setRunning(true)
                    self.onStatusChange("局域网登录服务已启动：\(self.config.localEndpoint)")
                case .failed(let error):
                    self.setRunning(false)
                    self.onStatusChange("局域网登录服务启动失败：\(error.localizedDescription)")
                case .cancelled:
                    self.setRunning(false)
                    self.onStatusChange("局域网登录服务已停止。")
                default:
                    break
                }
            }

            listener.newConnectionHandler = { [weak self] connection in
                self?.handle(connection: connection)
            }

            listener.start(queue: queue)
        } catch {
            setRunning(false)
            onStatusChange("局域网登录服务启动失败：\(error.localizedDescription)")
        }
    }

    private func handle(connection: NWConnection) {
        connection.start(queue: queue)
        receiveHTTPRequest(on: connection, buffer: Data())
    }

    private func receiveHTTPRequest(on connection: NWConnection, buffer: Data) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: Self.maxRequestBytes) { [weak self] data, _, isComplete, error in
            guard let self else {
                connection.cancel()
                return
            }

            var accumulated = buffer
            if let data, !data.isEmpty {
                accumulated.append(data)
            }

            if accumulated.count > Self.maxRequestBytes {
                self.sendAndClose(
                    self.httpResponse(status: "413 Payload Too Large", body: "Payload Too Large"),
                    on: connection
                )
                return
            }

            if error != nil || isComplete || Self.isCompleteHTTPRequest(accumulated) {
                self.respond(to: accumulated.isEmpty ? nil : accumulated, on: connection)
                return
            }

            self.receiveHTTPRequest(on: connection, buffer: accumulated)
        }
    }

    private func respond(to data: Data?, on connection: NWConnection) {
        Task { [weak self] in
            guard let self else {
                connection.cancel()
                return
            }
            let response = await self.makeResponse(for: data)
            self.queue.async { [weak self] in
                guard let self else {
                    connection.cancel()
                    return
                }
                self.sendAndClose(response, on: connection)
            }
        }
    }

    private func sendAndClose(_ response: Data, on connection: NWConnection) {
        connection.send(content: response, completion: .contentProcessed { _ in
            connection.cancel()
        })
    }

    internal static func isCompleteHTTPRequest(_ data: Data) -> Bool {
        guard let headerRange = data.range(of: headerTerminator) else {
            return false
        }
        let headerData = data[..<headerRange.lowerBound]
        guard let headerText = String(data: headerData, encoding: .utf8) else {
            return true
        }
        if let contentLength = parseContentLength(fromHeaderText: headerText) {
            return data.count >= headerRange.upperBound + contentLength
        }
        return true
    }

    private static func parseContentLength(fromHeaderText headerText: String) -> Int? {
        for line in headerText.split(separator: "\r\n").dropFirst() {
            guard let colonIndex = line.firstIndex(of: ":") else { continue }
            let name = line[..<colonIndex].trimmingCharacters(in: .whitespaces).lowercased()
            if name == "content-length" {
                let rawValue = line[line.index(after: colonIndex)...].trimmingCharacters(in: .whitespaces)
                if let value = Int(rawValue), value >= 0 {
                    return value
                }
            }
        }
        return nil
    }

    private static func parseContentType(fromHeaderText headerText: String) -> String? {
        for line in headerText.split(separator: "\r\n").dropFirst() {
            guard let colonIndex = line.firstIndex(of: ":") else { continue }
            let name = line[..<colonIndex].trimmingCharacters(in: .whitespaces).lowercased()
            if name == "content-type" {
                return line[line.index(after: colonIndex)...].trimmingCharacters(in: .whitespaces)
            }
        }
        return nil
    }

    internal func makeResponse(for data: Data?) async -> Data {
        guard let data else {
            return httpResponse(status: "400 Bad Request", body: "Bad Request")
        }

        let headerData: Data
        let rawBodyData: Data
        if let headerRange = data.range(of: Self.headerTerminator) {
            headerData = data[..<headerRange.lowerBound]
            rawBodyData = data[headerRange.upperBound...]
        } else {
            headerData = data
            rawBodyData = Data()
        }

        guard let headerText = String(data: headerData, encoding: .utf8),
              let firstLine = headerText.split(separator: "\r\n").first else {
            return httpResponse(status: "400 Bad Request", body: "Bad Request")
        }

        let parts = firstLine.split(separator: " ")
        guard parts.count >= 2 else {
            return httpResponse(status: "400 Bad Request", body: "Bad Request")
        }

        let method = String(parts[0]).uppercased()
        let target = String(parts[1])

        guard let components = URLComponents(string: "http://localhost\(target)") else {
            return httpResponse(status: "400 Bad Request", body: "Bad Request")
        }

        let contentLength = Self.parseContentLength(fromHeaderText: headerText)
        let bodyData: Data
        if let contentLength, rawBodyData.count > contentLength {
            bodyData = Data(rawBodyData.prefix(contentLength))
        } else {
            bodyData = Data(rawBodyData)
        }
        let contentType = Self.parseContentType(fromHeaderText: headerText)

        switch (method, components.path) {
        case ("OPTIONS", _):
            return optionsResponse()
        case ("GET", "/oauth/bangumi/start"):
            return handleStart()
        case ("POST", "/oauth/bangumi/token"):
            return await handleManualAccessTokenSubmission(bodyData: bodyData, contentType: contentType)
        case ("GET", "/oauth/bangumi/code"):
            return handleCodeRelay(components: components)
        case ("GET", "/oauth/bangumi"):
            return handleLocalCallbackFallback(components: components)
        default:
            if method != "GET" {
                return httpResponse(status: "405 Method Not Allowed", body: "Method Not Allowed")
            }
            return htmlResponse(
                status: "200 OK",
                body: """
                <html><body style="font-family:-apple-system;padding:24px;background:#111;color:#fff;">
                <h1>AniTV 局域网登录服务</h1>
                <p>Bangumi 回调地址：\(Self.htmlEscape(config.redirectURI))</p>
                <p>电视本地入口：\(Self.htmlEscape(config.localEndpoint))/oauth/bangumi/start</p>
                </body></html>
                """
            )
        }
    }

    private func pruneExpiredPendingSessions(now: Date = Date()) {
        pendingSessions = pendingSessions.filter { _, session in
            now.timeIntervalSince(session.createdAt) <= Self.pendingSessionTTL
        }
        if pendingSessions.count > Self.maxPendingSessions {
            let sortedKeys = pendingSessions
                .sorted { $0.value.createdAt < $1.value.createdAt }
                .prefix(pendingSessions.count - Self.maxPendingSessions)
                .map(\.key)
            for key in sortedKeys {
                pendingSessions.removeValue(forKey: key)
            }
        }
    }

    private func handleStart() -> Data {
        var oauthSectionHTML = """
        <p class="hint">当前未配置 OAuth 凭据，请使用下方 Access Token 登录。</p>
        """

        if !config.clientID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
           !config.clientSecret.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
           !config.redirectURI.isEmpty {
            let sessionID = UUID().uuidString
            let nonce = UUID().uuidString

            if let state = BangumiOAuthManager.makeLANState(
                tvEndpoint: config.localEndpoint,
                sessionID: sessionID,
                nonce: nonce
            ),
               let authorizationURL = BangumiOAuthManager.makeAuthorizationURL(
                clientID: config.clientID,
                redirectURI: config.redirectURI,
                state: state
               ) {
                let now = Date()
                pruneExpiredPendingSessions(now: now)
                pendingSessions[state] = PendingSession(
                    sessionID: sessionID,
                    nonce: nonce,
                    state: state,
                    createdAt: now
                )

                let escapedAuthURL = Self.htmlEscape(authorizationURL.absoluteString)
                oauthSectionHTML = """
                <p>点击下面的按钮后，会跳转到 Bangumi 官方授权页；如果授权后电视没有响应，请扫码重试或使用Apple设备登录按钮登录。</p>
                <p>建议使用原生相机App扫码打开或在默认浏览器中打开</p>
                <a class="button" href="\(escapedAuthURL)">继续前往 Bangumi 登录</a>
                """
            }
        }

        let escapedTokenCreateURL = Self.htmlEscape(Self.bangumiTokenCreateURL)

        return htmlResponse(
            status: "200 OK",
            body: """
            <html>
            <head>
            <meta charset="utf-8">
            <meta name="viewport" content="width=device-width, initial-scale=1">
            <style>
            * { box-sizing: border-box; }
            body { font-family: -apple-system, BlinkMacSystemFont, sans-serif; padding: 24px; background: #111827; color: #f9fafb; margin: 0; }
            .card { max-width: 560px; margin: 0 auto; background: #1f2937; border-radius: 20px; padding: 28px; }
            h1 { margin-top: 0; font-size: 24px; }
            h2 { margin: 0 0 10px; font-size: 18px; }
            p { color: #d1d5db; line-height: 1.5; }
            .hint { color: #fbbf24; }
            .divider { height: 1px; background: rgba(255, 255, 255, 0.12); margin: 26px 0; }
            a.button, button.button { display: inline-block; margin-top: 14px; padding: 14px 18px; border-radius: 12px; background: #2563eb; color: #fff; text-decoration: none; font-weight: 600; border: none; font-size: 16px; cursor: pointer; }
            a.button.secondary { background: #374151; }
            button.button.submit { width: 100%; margin-top: 14px; }
            button.button:disabled { opacity: 0.6; cursor: default; }
            .token-form { margin-top: 18px; }
            .token-form label { display: block; font-size: 14px; font-weight: 600; color: #e5e7eb; margin-bottom: 8px; }
            .token-form input[type="text"] { width: 100%; padding: 12px 14px; border-radius: 10px; border: 1px solid #4b5563; background: #111827; color: #f9fafb; font-size: 16px; }
            .token-form input[type="text"]:focus { outline: none; border-color: #60a5fa; }
            code { color: #93c5fd; word-break: break-all; }
            </style>
            </head>
            <body>
            <div class="card">
            <h1>连接 Bangumi 到 AniTV</h1>
            \(oauthSectionHTML)
            <div class="divider"></div>
            <h2>使用 Access Token 登录</h2>
            <p>如果 OAuth 授权遇到问题，也可以前往 Bangumi 生成个人 Access Token 并粘贴到下方提交。</p>
            <a class="button secondary" href="\(escapedTokenCreateURL)" target="_blank" rel="noopener noreferrer">前往获取 Access Token</a>
            <form class="token-form" method="POST" action="/oauth/bangumi/token" onsubmit="var btn=this.querySelector('button[type=submit]');if(btn){btn.disabled=true;btn.textContent='正在验证...';}">
            <label for="access_token">Access Token</label>
            <input id="access_token" name="access_token" type="text" placeholder="粘贴 Bangumi Access Token" autocomplete="off" autocapitalize="off" autocorrect="off" spellcheck="false" required>
            <button type="submit" class="button submit">提交 Access Token</button>
            </form>
            </div>
            </body>
            </html>
            """
        )
    }

    private func handleManualAccessTokenSubmission(bodyData: Data, contentType: String?) async -> Data {
        guard let rawBody = String(data: bodyData, encoding: .utf8),
              let extractedToken = Self.extractAccessToken(fromFormBody: rawBody, contentType: contentType) else {
            return htmlResponse(
                status: "400 Bad Request",
                body: Self.renderResultPage(
                    title: "Access Token 无效",
                    message: "请输入有效的 Bangumi Access Token。",
                    showRetryLink: true
                )
            )
        }

        let normalizedToken = Self.normalizeAccessToken(extractedToken)
        guard !normalizedToken.isEmpty else {
            return htmlResponse(
                status: "400 Bad Request",
                body: Self.renderResultPage(
                    title: "Access Token 无效",
                    message: "请输入有效的 Bangumi Access Token。",
                    showRetryLink: true
                )
            )
        }

        let result = await onManualAccessToken(normalizedToken)
        switch result {
        case .success(let displayName):
            let trimmedName = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
            let message = trimmedName.isEmpty
                ? "已连接 Bangumi 账号。现在可以回到 AniTV 继续。"
                : "已连接 Bangumi 账号：\(trimmedName)。现在可以回到 AniTV 继续。"
            return htmlResponse(
                status: "200 OK",
                body: Self.renderResultPage(
                    title: "Access Token 登录成功",
                    message: message,
                    showRetryLink: false
                )
            )
        case .failure(let error):
            return htmlResponse(
                status: "400 Bad Request",
                body: Self.renderResultPage(
                    title: "Access Token 登录失败",
                    message: error.localizedDescription,
                    showRetryLink: true
                )
            )
        }
    }

    internal static func extractAccessToken(fromFormBody body: String, contentType: String? = nil) -> String? {
        if let contentType,
           contentType.lowercased().contains("application/json"),
           let data = body.data(using: .utf8),
           let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let token = json["access_token"] as? String {
            return token
        }

        for pair in body.split(separator: "&", omittingEmptySubsequences: true) {
            let keyPart: Substring
            let valuePart: Substring
            if let equalIndex = pair.firstIndex(of: "=") {
                keyPart = pair[..<equalIndex]
                valuePart = pair[pair.index(after: equalIndex)...]
            } else {
                keyPart = pair
                valuePart = ""
            }

            let decodedKey = decodeFormURIComponent(String(keyPart))
            if decodedKey == "access_token" {
                return decodeFormURIComponent(String(valuePart))
            }
        }
        return nil
    }

    private static func decodeFormURIComponent(_ value: String) -> String {
        let withSpaces = value.replacingOccurrences(of: "+", with: " ")
        return withSpaces.removingPercentEncoding ?? withSpaces
    }

    internal static func normalizeAccessToken(_ rawValue: String) -> String {
        var trimmed = rawValue.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.lowercased().hasPrefix("bearer ") {
            trimmed = String(trimmed.dropFirst("bearer ".count)).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return trimmed
    }

    internal static func htmlEscape(_ string: String) -> String {
        string
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
            .replacingOccurrences(of: "'", with: "&#39;")
    }

    private static func renderResultPage(title: String, message: String, showRetryLink: Bool) -> String {
        let escapedTitle = htmlEscape(title)
        let escapedMessage = htmlEscape(message)
        let retryLinkHTML = showRetryLink
            ? "<a class=\"button\" href=\"/oauth/bangumi/start\">返回重试</a>"
            : ""

        return """
        <html>
        <head>
        <meta charset="utf-8">
        <meta name="viewport" content="width=device-width, initial-scale=1">
        <style>
        body { font-family: -apple-system, BlinkMacSystemFont, sans-serif; padding: 24px; background: #111827; color: #f9fafb; margin: 0; }
        .card { max-width: 560px; margin: 0 auto; background: #1f2937; border-radius: 20px; padding: 28px; }
        h1 { margin-top: 0; font-size: 24px; }
        p { color: #d1d5db; line-height: 1.5; word-break: break-word; }
        a.button { display: inline-block; margin-top: 16px; padding: 14px 18px; border-radius: 12px; background: #2563eb; color: #fff; text-decoration: none; font-weight: 600; }
        </style>
        </head>
        <body>
        <div class="card">
        <h1>\(escapedTitle)</h1>
        <p>\(escapedMessage)</p>
        \(retryLinkHTML)
        </div>
        </body>
        </html>
        """
    }

    private func handleLocalCallbackFallback(components: URLComponents) -> Data {
        let code = components.queryItems?.first(where: { $0.name == "code" })?.value
        let returnedState = components.queryItems?.first(where: { $0.name == "state" })?.value

        guard let code, !code.isEmpty else {
            return htmlResponse(
                status: "400 Bad Request",
                body: "<html><body>Bangumi callback missing code.</body></html>"
            )
        }

        pruneExpiredPendingSessions()
        guard let returnedState,
              pendingSessions.removeValue(forKey: returnedState) != nil else {
            return htmlResponse(
                status: "400 Bad Request",
                body: "<html><body>Bangumi callback state mismatch.</body></html>"
            )
        }

        let stableCode = String(code)
        let stableRedirectURI = String(config.redirectURI)

        onAuthorizationCode(stableCode, stableRedirectURI)

        return htmlResponse(
            status: "200 OK",
            body: """
            <html>
            <body style="font-family:-apple-system;padding:24px;background:#111;color:#fff;">
            <h1>Bangumi 授权已完成</h1>
            <p>你可以回到 AniTV 查看登录结果。</p>
            </body>
            </html>
            """
        )
    }

    private func handleCodeRelay(components: URLComponents) -> Data {
        let code = components.queryItems?.first(where: { $0.name == "code" })?.value
        let state = components.queryItems?.first(where: { $0.name == "state" })?.value
        let sessionID = components.queryItems?.first(where: { $0.name == "sessionId" })?.value
        let nonce = components.queryItems?.first(where: { $0.name == "nonce" })?.value

        guard let code, !code.isEmpty,
              let state, !state.isEmpty else {
            return htmlResponse(
                status: "400 Bad Request",
                body: """
                <html><body style="font-family:-apple-system;padding:24px;background:#111;color:#fff;">
                <h1>AniTV 登录失败</h1>
                <p>缺少 code 或 state。</p>
                </body></html>
                """
            )
        }

        pruneExpiredPendingSessions()
        guard !pendingSessions.isEmpty else {
            return htmlResponse(
                status: "409 Conflict",
                body: """
                <html><body style="font-family:-apple-system;padding:24px;background:#111;color:#fff;">
                <h1>AniTV 登录失败</h1>
                <p>电视端当前没有待处理的登录会话。</p>
                </body></html>
                """
            )
        }

        guard let pendingSession = pendingSessions[state],
              sessionID == pendingSession.sessionID,
              nonce == pendingSession.nonce else {
            return htmlResponse(
                status: "400 Bad Request",
                body: """
                <html><body style="font-family:-apple-system;padding:24px;background:#111;color:#fff;">
                <h1>AniTV 登录失败</h1>
                <p>登录会话校验失败。</p>
                </body></html>
                """
            )
        }

        pendingSessions.removeValue(forKey: state)
        let stableCode = String(code)
        let stableRedirectURI = String(config.redirectURI)

        onAuthorizationCode(stableCode, stableRedirectURI)

        return htmlResponse(
            status: "200 OK",
            body: """
            <html><body style="font-family:-apple-system;padding:24px;background:#111;color:#fff;">
            <h1>授权结果已发送到 AniTV</h1>
            <p>电视已收到 Bangumi code，正在交换 access token。</p>
            <p>现在可以回到电视继续。</p>
            </body></html>
            """
        )
    }

    private func htmlResponse(status: String, body: String) -> Data {
        httpResponse(
            status: status,
            headers: [
                "Content-Type: text/html; charset=utf-8",
                "Content-Length: \(body.utf8.count)"
            ],
            body: body
        )
    }

    private func optionsResponse() -> Data {
        httpResponse(
            status: "204 No Content",
            headers: [
                "Access-Control-Allow-Origin: *",
                "Access-Control-Allow-Methods: GET, POST, OPTIONS",
                "Access-Control-Allow-Headers: Content-Type",
                "Content-Length: 0"
            ],
            body: ""
        )
    }

    private func httpResponse(status: String, headers: [String] = [], body: String) -> Data {
        let response = ([
            "HTTP/1.1 \(status)",
            "Connection: close"
        ] + headers + ["", body]).joined(separator: "\r\n")
        return Data(response.utf8)
    }
}
