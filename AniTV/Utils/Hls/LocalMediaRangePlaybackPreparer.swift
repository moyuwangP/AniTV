//
//  LocalMediaRangePlaybackPreparer.swift
//  AniTV
//
//  Created by Codex on 2026/12/05.
//

import Darwin
import Foundation

nonisolated struct HttpByteRange: Equatable, Sendable {
    let start: Int64
    let end: Int64

    var length: Int64 {
        end - start + 1
    }

    static func parse(_ headerValue: String, totalLength: Int64) -> HttpByteRange? {
        guard totalLength > 0 else { return nil }
        let trimmed = headerValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 6 else { return nil }
        let prefixIndex = trimmed.index(trimmed.startIndex, offsetBy: 6)
        guard trimmed[..<prefixIndex].lowercased() == "bytes=" else { return nil }

        let spec = trimmed[prefixIndex...].trimmingCharacters(in: .whitespacesAndNewlines)
        guard !spec.isEmpty, !spec.contains(",") else { return nil }

        let parts = spec.split(separator: "-", maxSplits: 1, omittingEmptySubsequences: false)
        guard parts.count == 2 else { return nil }

        let startPart = parts[0].trimmingCharacters(in: .whitespaces)
        let endPart = parts[1].trimmingCharacters(in: .whitespaces)

        if startPart.isEmpty {
            // Suffix byte range: bytes=-N
            guard let suffix = Int64(endPart), suffix > 0 else { return nil }
            let start = max(Int64(0), totalLength - suffix)
            return HttpByteRange(start: start, end: totalLength - 1)
        }

        guard let start = Int64(startPart), start >= 0, start < totalLength else {
            return nil
        }

        if endPart.isEmpty {
            return HttpByteRange(start: start, end: totalLength - 1)
        }

        guard let rawEnd = Int64(endPart), rawEnd >= start else {
            return nil
        }
        let end = min(rawEnd, totalLength - 1)
        return HttpByteRange(start: start, end: end)
    }
}

nonisolated struct HttpContentRange: Equatable, Sendable {
    let start: Int64
    let end: Int64
    let totalLength: Int64

    static func parse(_ headerValue: String) -> HttpContentRange? {
        let trimmed = headerValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count > 6 else { return nil }
        let prefixIndex = trimmed.index(trimmed.startIndex, offsetBy: 6)
        guard trimmed[..<prefixIndex].lowercased() == "bytes " else { return nil }

        let remainder = trimmed[prefixIndex...].trimmingCharacters(in: .whitespaces)
        let slashParts = remainder.split(separator: "/", maxSplits: 1, omittingEmptySubsequences: false)
        guard slashParts.count == 2 else { return nil }

        let rangeParts = slashParts[0].split(separator: "-", maxSplits: 1, omittingEmptySubsequences: false)
        guard rangeParts.count == 2 else { return nil }

        guard let start = Int64(rangeParts[0].trimmingCharacters(in: .whitespaces)),
              let end = Int64(rangeParts[1].trimmingCharacters(in: .whitespaces)),
              let totalLength = Int64(slashParts[1].trimmingCharacters(in: .whitespaces)),
              start >= 0,
              end >= start,
              totalLength > end else {
            return nil
        }

        return HttpContentRange(start: start, end: end, totalLength: totalLength)
    }
}

nonisolated private final class UpstreamRangeStream: @unchecked Sendable {
    private static let highWaterBytes = 1_048_576
    private static let lowWaterBytes = 524_288

    private let condition = NSCondition()
    private var task: URLSessionDataTask?
    private var response: HTTPURLResponse?
    private var hasResponse = false
    private var chunks: [Data] = []
    private var bufferedBytes = 0
    private var isTaskSuspended = false
    private var isCompleted = false
    private var isCancelled = false
    private(set) var completionError: Error?

    func attachTask(_ task: URLSessionDataTask) {
        condition.lock()
        self.task = task
        let cancelled = isCancelled
        condition.unlock()
        if cancelled {
            task.cancel()
        }
    }

    func receiveResponse(_ response: HTTPURLResponse) {
        condition.lock()
        self.response = response
        self.hasResponse = true
        condition.broadcast()
        condition.unlock()
    }

    func enqueue(_ data: Data) {
        guard !data.isEmpty else { return }
        condition.lock()
        if isCancelled {
            condition.unlock()
            return
        }
        chunks.append(data)
        bufferedBytes += data.count
        if !isTaskSuspended, bufferedBytes >= Self.highWaterBytes {
            isTaskSuspended = true
            task?.suspend()
        }
        condition.broadcast()
        condition.unlock()
    }

    func complete(with error: Error?) {
        condition.lock()
        completionError = error
        isCompleted = true
        condition.broadcast()
        condition.unlock()
    }

    func waitForResponse() -> (HTTPURLResponse?, Error?) {
        condition.lock()
        while !hasResponse && !isCompleted && !isCancelled {
            condition.wait()
        }
        let resp = response
        let err = completionError
        condition.unlock()
        return (resp, err)
    }

    func nextChunk() -> Data? {
        condition.lock()
        while chunks.isEmpty && !isCompleted && !isCancelled {
            condition.wait()
        }
        if isCancelled || chunks.isEmpty {
            condition.unlock()
            return nil
        }
        let chunk = chunks.removeFirst()
        bufferedBytes = max(0, bufferedBytes - chunk.count)
        if isTaskSuspended, bufferedBytes <= Self.lowWaterBytes, !isCompleted, !isCancelled {
            isTaskSuspended = false
            task?.resume()
        }
        condition.unlock()
        return chunk
    }

    func cancel() {
        condition.lock()
        if isCancelled {
            condition.unlock()
            return
        }
        isCancelled = true
        chunks.removeAll()
        bufferedBytes = 0
        let activeTask = task
        condition.broadcast()
        condition.unlock()
        activeTask?.cancel()
    }
}

nonisolated private final class UpstreamRangeSessionDelegate: NSObject, URLSessionDataDelegate, @unchecked Sendable {
    private let lock = NSLock()
    private var streamsByTaskID: [Int: UpstreamRangeStream] = [:]

    func register(stream: UpstreamRangeStream, for task: URLSessionDataTask) {
        lock.lock()
        streamsByTaskID[task.taskIdentifier] = stream
        lock.unlock()
    }

    private func stream(for task: URLSessionTask) -> UpstreamRangeStream? {
        lock.lock()
        let s = streamsByTaskID[task.taskIdentifier]
        lock.unlock()
        return s
    }

    private func removeStream(for task: URLSessionTask) -> UpstreamRangeStream? {
        lock.lock()
        let s = streamsByTaskID.removeValue(forKey: task.taskIdentifier)
        lock.unlock()
        return s
    }

    func urlSession(
        _ session: URLSession,
        dataTask: URLSessionDataTask,
        didReceive response: URLResponse,
        completionHandler: @escaping @Sendable (URLSession.ResponseDisposition) -> Void
    ) {
        if let httpResponse = response as? HTTPURLResponse {
            stream(for: dataTask)?.receiveResponse(httpResponse)
        }
        completionHandler(.allow)
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        stream(for: dataTask)?.enqueue(data)
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        removeStream(for: task)?.complete(with: error)
    }
}

/// Lightweight local loopback HTTP proxy that fulfills AVPlayer byte-range requests
/// by stitching consecutive upstream 206 responses when an origin/CDN truncates Content-Range.
nonisolated final class LocalMediaRangeProxySession: @unchecked Sendable {
    let remoteURL: URL
    let totalLength: Int64
    let contentType: String
    let headers: [String: String]
    let pathExtension: String
    private(set) var port: Int = 0

    private var serverSocket: Int32 = -1
    private var isClosed = false
    private let lock = NSLock()
    private var activeClientFds: Set<Int32> = []
    private var activeStreams: [ObjectIdentifier: UpstreamRangeStream] = [:]

    private let sessionDelegate: UpstreamRangeSessionDelegate
    private let urlSession: URLSession

    var playURL: URL {
        URL(string: "http://127.0.0.1:\(port)/video.\(pathExtension)")!
    }

    init(
        remoteURL: URL,
        totalLength: Int64,
        contentType: String,
        headers: [String: String],
        pathExtension: String
    ) throws {
        self.remoteURL = remoteURL
        self.totalLength = totalLength
        self.contentType = contentType
        self.headers = headers
        self.pathExtension = pathExtension

        let delegate = UpstreamRangeSessionDelegate()
        let queue = OperationQueue()
        queue.maxConcurrentOperationCount = 1
        queue.name = "com.anitv.LocalMediaRangeProxySession.delegate"

        let config = URLSessionConfiguration.ephemeral
        config.urlCache = nil
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        config.timeoutIntervalForRequest = 30
        config.timeoutIntervalForResource = 3600
        config.httpMaximumConnectionsPerHost = 6

        self.sessionDelegate = delegate
        self.urlSession = URLSession(configuration: config, delegate: delegate, delegateQueue: queue)

        try startServer()
    }

    private func startServer() throws {
        serverSocket = socket(AF_INET, SOCK_STREAM, 0)
        guard serverSocket >= 0 else {
            urlSession.invalidateAndCancel()
            throw NSError(
                domain: "LocalMediaRangeProxy",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: "Failed to create socket"]
            )
        }

        var opt: Int32 = 1
        setsockopt(serverSocket, SOL_SOCKET, SO_REUSEADDR, &opt, socklen_t(MemoryLayout<Int32>.size))

        var addr = sockaddr_in()
        addr.sin_len = __uint8_t(MemoryLayout<sockaddr_in>.size)
        addr.sin_family = sa_family_t(AF_INET)
        addr.sin_port = 0
        addr.sin_addr.s_addr = inet_addr("127.0.0.1")

        let bindResult = withUnsafePointer(to: &addr) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                bind(serverSocket, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        guard bindResult >= 0 else {
            close(serverSocket)
            serverSocket = -1
            urlSession.invalidateAndCancel()
            throw NSError(
                domain: "LocalMediaRangeProxy",
                code: 2,
                userInfo: [NSLocalizedDescriptionKey: "Failed to bind socket"]
            )
        }

        var assignedAddr = sockaddr_in()
        var addrLen = socklen_t(MemoryLayout<sockaddr_in>.size)
        _ = withUnsafeMutablePointer(to: &assignedAddr) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                getsockname(serverSocket, $0, &addrLen)
            }
        }
        self.port = Int(UInt16(bigEndian: assignedAddr.sin_port))

        guard listen(serverSocket, 64) >= 0 else {
            close(serverSocket)
            serverSocket = -1
            urlSession.invalidateAndCancel()
            throw NSError(
                domain: "LocalMediaRangeProxy",
                code: 3,
                userInfo: [NSLocalizedDescriptionKey: "Failed to listen"]
            )
        }

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            self?.runLoop()
        }
    }

    private func runLoop() {
        while true {
            lock.lock()
            let closed = isClosed
            let fd = serverSocket
            lock.unlock()
            if closed || fd < 0 { break }

            var clientAddr = sockaddr_in()
            var clientLen = socklen_t(MemoryLayout<sockaddr_in>.size)
            let clientFd = withUnsafeMutablePointer(to: &clientAddr) {
                $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                    accept(fd, $0, &clientLen)
                }
            }
            if clientFd < 0 {
                if checkIsClosed() { break }
                continue
            }

            DispatchQueue.global(qos: .userInitiated).async { [weak self] in
                self?.handleClient(clientFd: clientFd)
            }
        }
    }

    private func checkIsClosed() -> Bool {
        lock.lock()
        let closed = isClosed
        lock.unlock()
        return closed
    }

    private func registerClient(_ fd: Int32) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        if isClosed { return false }
        activeClientFds.insert(fd)
        return true
    }

    private func unregisterClient(_ fd: Int32) {
        lock.lock()
        activeClientFds.remove(fd)
        lock.unlock()
        close(fd)
    }

    private func registerStream(_ stream: UpstreamRangeStream) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        if isClosed { return false }
        activeStreams[ObjectIdentifier(stream)] = stream
        return true
    }

    private func unregisterStream(_ stream: UpstreamRangeStream) {
        lock.lock()
        activeStreams.removeValue(forKey: ObjectIdentifier(stream))
        lock.unlock()
    }

    private func handleClient(clientFd: Int32) {
        var noSigPipe: Int32 = 1
        setsockopt(clientFd, SOL_SOCKET, SO_NOSIGPIPE, &noSigPipe, socklen_t(MemoryLayout<Int32>.size))

        var rcvTimeout = timeval(tv_sec: 5, tv_usec: 0)
        setsockopt(clientFd, SOL_SOCKET, SO_RCVTIMEO, &rcvTimeout, socklen_t(MemoryLayout<timeval>.size))

        guard registerClient(clientFd) else {
            close(clientFd)
            return
        }
        defer { unregisterClient(clientFd) }

        guard let requestHeaderString = readHTTPRequestHeaders(from: clientFd) else {
            return
        }

        let lines = requestHeaderString.components(separatedBy: "\r\n")
        guard let requestLine = lines.first else {
            sendSimpleError(clientFd: clientFd, status: 400, reason: "Bad Request")
            return
        }
        let parts = requestLine.split(separator: " ", omittingEmptySubsequences: true)
        guard parts.count >= 2 else {
            sendSimpleError(clientFd: clientFd, status: 400, reason: "Bad Request")
            return
        }

        let method = String(parts[0]).uppercased()
        guard method == "GET" || method == "HEAD" else {
            sendSimpleError(clientFd: clientFd, status: 405, reason: "Method Not Allowed")
            return
        }

        var rangeHeaderValue: String?
        for line in lines.dropFirst() {
            guard let colonIndex = line.firstIndex(of: ":") else { continue }
            let name = line[..<colonIndex].trimmingCharacters(in: .whitespaces).lowercased()
            if name == "range" {
                rangeHeaderValue = line[line.index(after: colonIndex)...].trimmingCharacters(in: .whitespaces)
                break
            }
        }

        let requestedRange: HttpByteRange
        let statusCode: Int
        let statusText: String
        if let rangeHeaderValue {
            guard let parsedRange = HttpByteRange.parse(rangeHeaderValue, totalLength: totalLength) else {
                sendRangeNotSatisfiable(clientFd: clientFd)
                return
            }
            requestedRange = parsedRange
            statusCode = 206
            statusText = "Partial Content"
        } else {
            requestedRange = HttpByteRange(start: 0, end: totalLength - 1)
            statusCode = 200
            statusText = "OK"
        }

        var headerLines = [
            "HTTP/1.1 \(statusCode) \(statusText)",
            "Content-Type: \(contentType)",
            "Accept-Ranges: bytes",
            "Content-Length: \(requestedRange.length)",
            "Cache-Control: no-store",
            "Connection: close"
        ]
        if statusCode == 206 {
            headerLines.append("Content-Range: bytes \(requestedRange.start)-\(requestedRange.end)/\(totalLength)")
        }
        let responseHeader = headerLines.joined(separator: "\r\n") + "\r\n\r\n"
        guard writeAll(fd: clientFd, data: Data(responseHeader.utf8)) else {
            return
        }

        if method == "HEAD" {
            return
        }

        streamRange(clientFd: clientFd, range: requestedRange)
    }

    private func streamRange(clientFd: Int32, range: HttpByteRange) {
        var currentOffset = range.start
        let requestedEnd = range.end

        while currentOffset <= requestedEnd && !checkIsClosed() {
            var request = URLRequest(url: remoteURL)
            request.httpMethod = "GET"
            request.cachePolicy = .reloadIgnoringLocalCacheData
            for (key, value) in headers {
                request.setValue(value, forHTTPHeaderField: key)
            }
            request.setValue("bytes=\(currentOffset)-\(requestedEnd)", forHTTPHeaderField: "Range")
            request.setValue("identity", forHTTPHeaderField: "Accept-Encoding")

            let stream = UpstreamRangeStream()
            guard registerStream(stream) else {
                return
            }

            let task = urlSession.dataTask(with: request)
            sessionDelegate.register(stream: stream, for: task)
            stream.attachTask(task)
            task.resume()

            defer {
                stream.cancel()
                unregisterStream(stream)
            }

            let (httpResponse, earlyError) = stream.waitForResponse()
            guard let httpResponse else {
                _ = earlyError
                return
            }

            if httpResponse.statusCode == 206 {
                let rawContentRange = httpResponse.value(forHTTPHeaderField: "Content-Range") ?? ""
                guard let parsedContentRange = HttpContentRange.parse(rawContentRange),
                      parsedContentRange.start == currentOffset,
                      parsedContentRange.totalLength == totalLength else {
                    return
                }
            } else if httpResponse.statusCode == 200 {
                guard currentOffset == 0 else {
                    return
                }
            } else {
                return
            }

            var receivedThisSubRequest: Int64 = 0
            while currentOffset <= requestedEnd && !checkIsClosed() {
                guard let chunk = stream.nextChunk() else {
                    break
                }
                let remaining = requestedEnd - currentOffset + 1
                let bytesToSendCount = Int(min(Int64(chunk.count), remaining))
                guard bytesToSendCount > 0 else { break }

                let slice = bytesToSendCount == chunk.count ? chunk : chunk.prefix(bytesToSendCount)
                guard writeAll(fd: clientFd, data: slice) else {
                    return
                }
                currentOffset += Int64(bytesToSendCount)
                receivedThisSubRequest += Int64(bytesToSendCount)
            }

            if currentOffset > requestedEnd {
                return
            }
            guard receivedThisSubRequest > 0, stream.completionError == nil else {
                return
            }
        }
    }

    private func readHTTPRequestHeaders(from fd: Int32) -> String? {
        var buffer = Data()
        var scratch = [UInt8](repeating: 0, count: 4096)
        let delimiter = Data("\r\n\r\n".utf8)
        let maxHeaderBytes = 16_384

        while buffer.count < maxHeaderBytes {
            let bytesRead = scratch.withUnsafeMutableBytes { rawBuffer in
                read(fd, rawBuffer.baseAddress!, rawBuffer.count)
            }
            if bytesRead > 0 {
                buffer.append(scratch, count: bytesRead)
                if let range = buffer.range(of: delimiter) {
                    return String(data: buffer[..<range.lowerBound], encoding: .utf8)
                }
            } else if bytesRead < 0 && errno == EINTR {
                continue
            } else {
                return nil
            }
        }
        return nil
    }

    private func writeAll(fd: Int32, data: Data) -> Bool {
        data.withUnsafeBytes { rawBuffer in
            guard let base = rawBuffer.baseAddress else { return true }
            var totalWritten = 0
            while totalWritten < data.count {
                if checkIsClosed() { return false }
                let written = Darwin.write(fd, base.advanced(by: totalWritten), data.count - totalWritten)
                if written > 0 {
                    totalWritten += written
                } else if written < 0 && errno == EINTR {
                    continue
                } else {
                    return false
                }
            }
            return true
        }
    }

    private func sendSimpleError(clientFd: Int32, status: Int, reason: String) {
        let header = "HTTP/1.1 \(status) \(reason)\r\nContent-Length: 0\r\nConnection: close\r\n\r\n"
        _ = writeAll(fd: clientFd, data: Data(header.utf8))
    }

    private func sendRangeNotSatisfiable(clientFd: Int32) {
        let header = "HTTP/1.1 416 Range Not Satisfiable\r\nContent-Range: bytes */\r\n".replacingOccurrences(
            of: "bytes */\r\n",
            with: "bytes */\(totalLength)\r\n"
        ) + "Content-Length: 0\r\nConnection: close\r\n\r\n"
        _ = writeAll(fd: clientFd, data: Data(header.utf8))
    }

    func closeServer() {
        lock.lock()
        if isClosed {
            lock.unlock()
            return
        }
        isClosed = true
        let fd = serverSocket
        serverSocket = -1
        let clientFds = Array(activeClientFds)
        let streams = Array(activeStreams.values)
        lock.unlock()

        for stream in streams {
            stream.cancel()
        }
        for clientFd in clientFds {
            shutdown(clientFd, SHUT_RDWR)
        }
        if fd >= 0 {
            close(fd)
        }
        urlSession.invalidateAndCancel()
    }

    deinit {
        closeServer()
    }
}

/// Probes progressive remote media URLs (such as .mp4) and starts a local loopback
/// Range-stitching proxy when the upstream supports HTTP 206 byte ranges.
@MainActor
final class LocalMediaRangePlaybackPreparer {
    static let shared = LocalMediaRangePlaybackPreparer()

    private var currentSession: LocalMediaRangeProxySession?

    private init() {}

    struct PreparedResult {
        let playUrl: URL
        let session: LocalMediaRangeProxySession?
    }

    func prepare(url: String, headers: [String: String], cookieString: String = "") async -> PreparedResult {
        guard let requestedUrl = URL(string: url),
              let scheme = requestedUrl.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              requestedUrl.pathExtension.lowercased() != "m3u8",
              !url.lowercased().contains(".m3u8") else {
            stopCurrentSession()
            return PreparedResult(playUrl: URL(string: url)!, session: nil)
        }

        let sanitizedHeaders = Self.sanitizeHeaders(headers, cookieString: cookieString)

        do {
            var effectiveHeaders = sanitizedHeaders
            var probeResult = try await Self.probeRangeSupport(url: requestedUrl, headers: effectiveHeaders)
            if (probeResult.response.statusCode == 400 || probeResult.response.statusCode == 403 || probeResult.response.statusCode == 405),
               !effectiveHeaders.isEmpty {
                effectiveHeaders = [:]
                probeResult = try await Self.probeRangeSupport(url: requestedUrl, headers: effectiveHeaders)
            }

            let response = probeResult.response
            guard response.statusCode == 206,
                  let rawContentRange = response.value(forHTTPHeaderField: "Content-Range"),
                  let parsedRange = HttpContentRange.parse(rawContentRange),
                  parsedRange.start == 0,
                  parsedRange.totalLength > 0 else {
                stopCurrentSession()
                return PreparedResult(playUrl: requestedUrl, session: nil)
            }

            let rawContentType = (response.value(forHTTPHeaderField: "Content-Type") ?? "video/mp4")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let normalizedContentType = rawContentType.isEmpty ? "video/mp4" : rawContentType
            let lowerContentType = normalizedContentType.lowercased()

            if lowerContentType.contains("mpegurl") || lowerContentType.contains("m3u8") {
                stopCurrentSession()
                return PreparedResult(playUrl: requestedUrl, session: nil)
            }

            if (lowerContentType.hasPrefix("text/") || lowerContentType.contains("application/")) &&
               probeResult.data.starts(with: Data("#E".utf8)) {
                stopCurrentSession()
                return PreparedResult(playUrl: requestedUrl, session: nil)
            }

            let resolvedURL = response.url ?? requestedUrl
            let pathExtension = Self.resolvedPathExtension(for: resolvedURL, contentType: lowerContentType)

            let session = try LocalMediaRangeProxySession(
                remoteURL: resolvedURL,
                totalLength: parsedRange.totalLength,
                contentType: normalizedContentType,
                headers: effectiveHeaders,
                pathExtension: pathExtension
            )
            currentSession?.closeServer()
            currentSession = session
            print("🛡️ [MediaRangePreparer] Started Range-stitching proxy for \(resolvedURL.lastPathComponent) (size=\(parsedRange.totalLength)) -> \(session.playURL)")
            return PreparedResult(playUrl: session.playURL, session: session)
        } catch {
            print("⚠️ [MediaRangePreparer] Probe failed (\(error.localizedDescription)); falling back to direct URL.")
            stopCurrentSession()
            return PreparedResult(playUrl: requestedUrl, session: nil)
        }
    }

    func stopCurrentSession() {
        currentSession?.closeServer()
        currentSession = nil
    }

    nonisolated static func sanitizeHeaders(
        _ headers: [String: String],
        cookieString: String
    ) -> [String: String] {
        var result: [String: String] = [:]
        var hasCookie = false
        for (key, value) in headers {
            let trimmedKey = key.trimmingCharacters(in: .whitespacesAndNewlines)
            let trimmedValue = value.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmedKey.isEmpty, !trimmedValue.isEmpty else { continue }
            let lowerKey = trimmedKey.lowercased()
            if lowerKey == "host" || lowerKey == "range" || lowerKey == "accept-encoding" {
                continue
            }
            if lowerKey == "cookie" {
                hasCookie = true
            }
            result[trimmedKey] = trimmedValue
        }
        let trimmedCookie = cookieString.trimmingCharacters(in: .whitespacesAndNewlines)
        if !hasCookie, !trimmedCookie.isEmpty {
            result["Cookie"] = trimmedCookie
        }
        return result
    }

    nonisolated private static func resolvedPathExtension(for url: URL, contentType: String) -> String {
        let ext = url.pathExtension.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if !ext.isEmpty, ext.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber) }) {
            return ext
        }
        if contentType.contains("quicktime") { return "mov" }
        if contentType.contains("m4v") { return "m4v" }
        return "mp4"
    }

    nonisolated private static func probeRangeSupport(
        url: URL,
        headers: [String: String]
    ) async throws -> (data: Data, response: HTTPURLResponse) {
        let config = URLSessionConfiguration.ephemeral
        config.urlCache = nil
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        config.timeoutIntervalForRequest = 8
        config.timeoutIntervalForResource = 8
        let session = URLSession(configuration: config)
        defer { session.finishTasksAndInvalidate() }

        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.timeoutInterval = 8
        for (key, value) in headers {
            request.setValue(value, forHTTPHeaderField: key)
        }
        request.setValue("bytes=0-1", forHTTPHeaderField: "Range")
        request.setValue("identity", forHTTPHeaderField: "Accept-Encoding")

        let (data, response) = try await session.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse else {
            throw URLError(.badServerResponse)
        }
        return (data, httpResponse)
    }
}
