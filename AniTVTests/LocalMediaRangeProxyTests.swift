//
//  LocalMediaRangeProxyTests.swift
//  AniTVTests
//
//  Created by Codex on 2026/12/05.
//

import Darwin
import Foundation
import XCTest
@testable import AniTV

private final class MockTruncatingRangeServer: @unchecked Sendable {
    private let payload: Data
    private let maxChunkBytes: Int
    private let contentType: String
    private var serverSocket: Int32 = -1
    private(set) var port: Int = 0
    private let lock = NSLock()
    private var isClosed = false
    private(set) var receivedRanges: [String] = []
    private(set) var receivedReferers: [String] = []

    init(payload: Data, maxChunkBytes: Int = 128 * 1024, contentType: String = "video/mp4") throws {
        self.payload = payload
        self.maxChunkBytes = maxChunkBytes
        self.contentType = contentType
        try start()
    }

    var baseURLString: String {
        "http://127.0.0.1:\(port)"
    }

    private func start() throws {
        serverSocket = socket(AF_INET, SOCK_STREAM, 0)
        guard serverSocket >= 0 else {
            throw NSError(domain: "MockTruncatingRangeServer", code: 1)
        }
        var opt: Int32 = 1
        setsockopt(serverSocket, SOL_SOCKET, SO_REUSEADDR, &opt, socklen_t(MemoryLayout<Int32>.size))

        var addr = sockaddr_in()
        addr.sin_len = __uint8_t(MemoryLayout<sockaddr_in>.size)
        addr.sin_family = sa_family_t(AF_INET)
        addr.sin_port = 0
        addr.sin_addr.s_addr = inet_addr("127.0.0.1")

        let bindRes = withUnsafePointer(to: &addr) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                bind(serverSocket, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        guard bindRes >= 0 else {
            close(serverSocket)
            throw NSError(domain: "MockTruncatingRangeServer", code: 2)
        }

        var assignedAddr = sockaddr_in()
        var addrLen = socklen_t(MemoryLayout<sockaddr_in>.size)
        _ = withUnsafeMutablePointer(to: &assignedAddr) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                getsockname(serverSocket, $0, &addrLen)
            }
        }
        port = Int(UInt16(bigEndian: assignedAddr.sin_port))

        guard listen(serverSocket, 32) >= 0 else {
            close(serverSocket)
            throw NSError(domain: "MockTruncatingRangeServer", code: 3)
        }

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            self?.acceptLoop()
        }
    }

    private func acceptLoop() {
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
                if closed { break }
                continue
            }
            DispatchQueue.global(qos: .userInitiated).async { [weak self] in
                self?.handle(clientFd: clientFd)
            }
        }
    }

    private func handle(clientFd: Int32) {
        var noSigPipe: Int32 = 1
        setsockopt(clientFd, SOL_SOCKET, SO_NOSIGPIPE, &noSigPipe, socklen_t(MemoryLayout<Int32>.size))
        defer { close(clientFd) }

        var buffer = Data()
        var scratch = [UInt8](repeating: 0, count: 4096)
        let delimiter = Data("\r\n\r\n".utf8)
        while buffer.count < 16_384 {
            let n = scratch.withUnsafeMutableBytes { read(clientFd, $0.baseAddress!, $0.count) }
            if n > 0 {
                buffer.append(scratch, count: n)
                if buffer.range(of: delimiter) != nil { break }
            } else {
                return
            }
        }

        guard let headerString = String(data: buffer, encoding: .utf8) else { return }
        let lines = headerString.components(separatedBy: "\r\n")
        var rangeHeader: String?
        var refererHeader: String?
        for line in lines.dropFirst() {
            guard let colon = line.firstIndex(of: ":") else { continue }
            let k = line[..<colon].trimmingCharacters(in: .whitespaces).lowercased()
            let v = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
            if k == "range" { rangeHeader = v }
            if k == "referer" { refererHeader = v }
        }

        lock.lock()
        if let rangeHeader { receivedRanges.append(rangeHeader) }
        if let refererHeader { receivedReferers.append(refererHeader) }
        lock.unlock()

        let totalLength = Int64(payload.count)
        if let rangeHeader, let parsed = HttpByteRange.parse(rangeHeader, totalLength: totalLength) {
            let truncatedEnd = min(parsed.end, parsed.start + Int64(maxChunkBytes) - 1)
            let bodyLength = truncatedEnd - parsed.start + 1
            let header = [
                "HTTP/1.1 206 Partial Content",
                "Content-Type: \(contentType)",
                "Accept-Ranges: bytes",
                "Content-Range: bytes \(parsed.start)-\(truncatedEnd)/\(totalLength)",
                "Content-Length: \(bodyLength)",
                "Connection: close",
                "",
                ""
            ].joined(separator: "\r\n")
            _ = writeData(fd: clientFd, data: Data(header.utf8))
            let slice = payload.subdata(in: Int(parsed.start)..<Int(truncatedEnd + 1))
            _ = writeData(fd: clientFd, data: slice)
        } else {
            let header = [
                "HTTP/1.1 200 OK",
                "Content-Type: \(contentType)",
                "Accept-Ranges: bytes",
                "Content-Length: \(totalLength)",
                "Connection: close",
                "",
                ""
            ].joined(separator: "\r\n")
            _ = writeData(fd: clientFd, data: Data(header.utf8))
            _ = writeData(fd: clientFd, data: payload)
        }
    }

    private func writeData(fd: Int32, data: Data) -> Bool {
        data.withUnsafeBytes { raw in
            guard let base = raw.baseAddress else { return true }
            var sent = 0
            while sent < data.count {
                let n = Darwin.write(fd, base.advanced(by: sent), data.count - sent)
                if n > 0 {
                    sent += n
                } else if n < 0 && errno == EINTR {
                    continue
                } else {
                    return false
                }
            }
            return true
        }
    }

    func stop() {
        lock.lock()
        if isClosed {
            lock.unlock()
            return
        }
        isClosed = true
        let fd = serverSocket
        serverSocket = -1
        lock.unlock()
        if fd >= 0 {
            close(fd)
        }
    }

    deinit {
        stop()
    }
}

final class LocalMediaRangeProxyTests: XCTestCase {

    func testHttpByteRangeParsing() {
        XCTAssertEqual(HttpByteRange.parse("bytes=0-1", totalLength: 1000), HttpByteRange(start: 0, end: 1))
        XCTAssertEqual(HttpByteRange.parse("bytes=12288-439222271", totalLength: 440315845), HttpByteRange(start: 12288, end: 439222271))
        XCTAssertEqual(HttpByteRange.parse("bytes=900-9999", totalLength: 1000), HttpByteRange(start: 900, end: 999))
        XCTAssertEqual(HttpByteRange.parse("bytes=100-", totalLength: 1000), HttpByteRange(start: 100, end: 999))
        XCTAssertEqual(HttpByteRange.parse("bytes=-10", totalLength: 1000), HttpByteRange(start: 990, end: 999))
        XCTAssertEqual(HttpByteRange.parse("bytes=-5000", totalLength: 1000), HttpByteRange(start: 0, end: 999))

        XCTAssertNil(HttpByteRange.parse("bytes=1000-", totalLength: 1000))
        XCTAssertNil(HttpByteRange.parse("bytes=500-400", totalLength: 1000))
        XCTAssertNil(HttpByteRange.parse("bytes=-0", totalLength: 1000))
        XCTAssertNil(HttpByteRange.parse("bytes=0-10, 20-30", totalLength: 1000))
        XCTAssertNil(HttpByteRange.parse("items=0-10", totalLength: 1000))
        XCTAssertNil(HttpByteRange.parse("bytes=0-1", totalLength: 0))
    }

    func testHttpContentRangeParsing() {
        XCTAssertEqual(
            HttpContentRange.parse("bytes 12288-528045/440315845"),
            HttpContentRange(start: 12288, end: 528045, totalLength: 440315845)
        )
        XCTAssertEqual(
            HttpContentRange.parse("BYTES 0-1/2"),
            HttpContentRange(start: 0, end: 1, totalLength: 2)
        )
        XCTAssertNil(HttpContentRange.parse("bytes */440315845"))
        XCTAssertNil(HttpContentRange.parse("bytes 10-5/100"))
        XCTAssertNil(HttpContentRange.parse("bytes 0-100/100"))
        XCTAssertNil(HttpContentRange.parse("invalid"))
    }

    @MainActor
    func testProxyStitchesTruncated206Responses() async throws {
        let totalSize = 1_572_864 // 1.5 MB
        var bytes = Data(count: totalSize)
        bytes.withUnsafeMutableBytes { raw in
            guard let ptr = raw.bindMemory(to: UInt8.self).baseAddress else { return }
            for i in 0..<totalSize {
                ptr[i] = UInt8((i &* 31 &+ (i >> 8)) & 0xFF)
            }
        }

        let server = try MockTruncatingRangeServer(payload: bytes, maxChunkBytes: 128 * 1024)
        defer { server.stop() }
        defer { LocalMediaRangePlaybackPreparer.shared.stopCurrentSession() }

        let targetURL = "\(server.baseURLString)/Nisemonogatari/01.mp4"
        let prepared = await LocalMediaRangePlaybackPreparer.shared.prepare(
            url: targetURL,
            headers: ["Referer": "https://example.com/"]
        )

        XCTAssertNotNil(prepared.session)
        XCTAssertEqual(prepared.playUrl.host, "127.0.0.1")
        XCTAssertEqual(prepared.playUrl.pathExtension, "mp4")

        let session = URLSession(configuration: .ephemeral)
        defer { session.invalidateAndCancel() }

        // 1. Range spanning ~1 MB should be stitched transparently across multiple 128 KB upstream 206s
        var rangeReq = URLRequest(url: prepared.playUrl)
        rangeReq.setValue("bytes=12288-1048575", forHTTPHeaderField: "Range")
        let (rangeData, rangeResp) = try await session.data(for: rangeReq)
        let httpRangeResp = try XCTUnwrap(rangeResp as? HTTPURLResponse)
        XCTAssertEqual(httpRangeResp.statusCode, 206)
        XCTAssertEqual(httpRangeResp.value(forHTTPHeaderField: "Content-Range"), "bytes 12288-1048575/\(totalSize)")
        XCTAssertEqual(httpRangeResp.value(forHTTPHeaderField: "Content-Length"), "1036288")
        XCTAssertEqual(rangeData, bytes.subdata(in: 12288..<1048576))
        XCTAssertGreaterThanOrEqual(server.receivedRanges.count, 9) // 1 initial probe + >= 8 stitched chunks
        XCTAssertTrue(server.receivedReferers.allSatisfy { $0 == "https://example.com/" })

        // 2. HEAD request returns Content-Length and empty body
        var headReq = URLRequest(url: prepared.playUrl)
        headReq.httpMethod = "HEAD"
        let (headData, headResp) = try await session.data(for: headReq)
        let httpHeadResp = try XCTUnwrap(headResp as? HTTPURLResponse)
        XCTAssertEqual(httpHeadResp.statusCode, 200)
        XCTAssertEqual(httpHeadResp.value(forHTTPHeaderField: "Content-Length"), "\(totalSize)")
        XCTAssertTrue(headData.isEmpty)

        // 3. Out-of-bounds Range returns 416
        var invalidReq = URLRequest(url: prepared.playUrl)
        invalidReq.setValue("bytes=99999999-", forHTTPHeaderField: "Range")
        let (_, invalidResp) = try await session.data(for: invalidReq)
        let httpInvalidResp = try XCTUnwrap(invalidResp as? HTTPURLResponse)
        XCTAssertEqual(httpInvalidResp.statusCode, 416)

        // 4. Early client disconnect does not crash proxy; subsequent request still succeeds
        let proxyPort = try XCTUnwrap(prepared.playUrl.port)
        let rawSock = socket(AF_INET, SOCK_STREAM, 0)
        XCTAssertGreaterThanOrEqual(rawSock, 0)
        var addr = sockaddr_in()
        addr.sin_len = __uint8_t(MemoryLayout<sockaddr_in>.size)
        addr.sin_family = sa_family_t(AF_INET)
        addr.sin_port = UInt16(proxyPort).bigEndian
        addr.sin_addr.s_addr = inet_addr("127.0.0.1")
        let connRes = withUnsafePointer(to: &addr) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                connect(rawSock, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        XCTAssertEqual(connRes, 0)
        let rawReq = "GET /video.mp4 HTTP/1.1\r\nHost: 127.0.0.1:\(proxyPort)\r\nRange: bytes=0-\r\n\r\n"
        _ = rawReq.withCString { Darwin.write(rawSock, $0, strlen($0)) }
        var recvBuf = [UInt8](repeating: 0, count: 16_384)
        _ = Darwin.read(rawSock, &recvBuf, recvBuf.count)
        close(rawSock) // Abruptly disconnect mid-stream

        var followReq = URLRequest(url: prepared.playUrl)
        followReq.setValue("bytes=0-4095", forHTTPHeaderField: "Range")
        let (followData, followResp) = try await session.data(for: followReq)
        let httpFollowResp = try XCTUnwrap(followResp as? HTTPURLResponse)
        XCTAssertEqual(httpFollowResp.statusCode, 206)
        XCTAssertEqual(followData, bytes.subdata(in: 0..<4096))
    }

    @MainActor
    func testPreparerSkipsM3u8AndHlsContentType() async throws {
        defer { LocalMediaRangePlaybackPreparer.shared.stopCurrentSession() }

        let m3u8URL = "https://example.com/live/index.m3u8?token=abc"
        let m3u8Prepared = await LocalMediaRangePlaybackPreparer.shared.prepare(url: m3u8URL, headers: [:])
        XCTAssertNil(m3u8Prepared.session)
        XCTAssertEqual(m3u8Prepared.playUrl.absoluteString, m3u8URL)

        let hlsPayload = Data("#EXTM3U\n#EXT-X-VERSION:3\n#EXT-X-ENDLIST\n".utf8)
        let hlsServer = try MockTruncatingRangeServer(
            payload: hlsPayload,
            contentType: "application/vnd.apple.mpegurl"
        )
        defer { hlsServer.stop() }

        let extensionlessURL = "\(hlsServer.baseURLString)/stream"
        let hlsPrepared = await LocalMediaRangePlaybackPreparer.shared.prepare(url: extensionlessURL, headers: [:])
        XCTAssertNil(hlsPrepared.session)
        XCTAssertEqual(hlsPrepared.playUrl.absoluteString, extensionlessURL)
    }
}
