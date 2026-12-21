import Darwin
import XCTest
@testable import StarkBarCore

final class LocalHTTPServerTests: XCTestCase {
    func testHealthAndHookEventStayOnLoopback() throws {
        let received = expectation(description: "event")
        let (server, port) = try ServerHarness.start(for: self) { source, data in
            XCTAssertEqual(source, .cursor)
            XCTAssertTrue((String(data: data, encoding: .utf8) ?? "").contains("sessionStart"))
            received.fulfill()
        }
        defer { server.stop() }

        let health = try String(contentsOf: URL(string: "http://127.0.0.1:\(port)/health")!, encoding: .utf8)
        XCTAssertTrue(health.contains("starkbar"))

        let post = expectation(description: "post")
        hookRequest(port: port, path: "/v1/hooks/cursor", body: #"{"hook_event_name":"sessionStart","session_id":"abc"}"#) { status in
            XCTAssertEqual(status, 200)
            post.fulfill()
        }
        wait(for: [post, received], timeout: 3)
    }

    func testClaudePayloadLargerThanSixtyFourKilobytesIsAccepted() throws {
        let received = expectation(description: "large event")
        let (server, port) = try ServerHarness.start(for: self) { source, data in
            XCTAssertEqual(source, .claudeCode)
            XCTAssertGreaterThan(data.count, 65_536)
            received.fulfill()
        }
        defer { server.stop() }

        let padding = String(repeating: "a", count: 70_000)
        let post = expectation(description: "large post")
        hookRequest(port: port, path: "/v1/hooks/claude", body: #"{"hook_event_name":"UserPromptSubmit","session_id":"large","prompt":"\#(padding)"}"#) { status in
            XCTAssertEqual(status, 200)
            post.fulfill()
        }
        wait(for: [post, received], timeout: 3)
    }

    func testSimulatorRouteRequiresTheSameHeader() throws {
        let counter = EventCounter()
        let (server, port) = try ServerHarness.start(for: self) { _, _ in counter.increment() }
        defer { server.stop() }

        let body = #"{"hook_event_name":"stop","session_id":"s"}"#
        let withoutHeader = RawHTTP.exchange(port: port, request: RawHTTP.post(port: port, path: "/v1/events", body: body, extraHeaders: [:], includeHook: false))
        XCTAssertEqual(RawHTTP.status(withoutHeader), 403)
        let withHeader = RawHTTP.exchange(port: port, request: RawHTTP.post(port: port, path: "/v1/events", body: body))
        XCTAssertEqual(RawHTTP.status(withHeader), 200)
        XCTAssertEqual(counter.value, 1)
    }

    func testInvalidContentLengthNeverCrashesAndServerKeepsServing() throws {
        let counter = EventCounter()
        let (server, port) = try ServerHarness.start(for: self) { _, _ in counter.increment() }
        defer { server.stop() }

        for value in ["-1", "abc", "1.5", "99999999999999999999"] {
            let request = "POST /v1/hooks/cursor HTTP/1.1\r\nHost: 127.0.0.1:\(port)\r\nContent-Type: application/json\r\nX-StarkBar-Hook: starkbar\r\nContent-Length: \(value)\r\n\r\n{}"
            XCTAssertEqual(RawHTTP.status(RawHTTP.exchange(port: port, request: request)), 400, "valor \(value)")
        }

        let duplicate = "POST /v1/hooks/cursor HTTP/1.1\r\nHost: 127.0.0.1:\(port)\r\nContent-Length: 2\r\nContent-Length: 2\r\n\r\n{}"
        XCTAssertEqual(RawHTTP.status(RawHTTP.exchange(port: port, request: duplicate)), 400)

        let huge = "POST /v1/hooks/cursor HTTP/1.1\r\nHost: 127.0.0.1:\(port)\r\nContent-Length: \(RequestValidator.maxBodyBytes + 1)\r\n\r\n"
        XCTAssertEqual(RawHTTP.status(RawHTTP.exchange(port: port, request: huge)), 413)

        let missing = "POST /v1/hooks/cursor HTTP/1.1\r\nHost: 127.0.0.1:\(port)\r\n\r\n"
        XCTAssertEqual(RawHTTP.status(RawHTTP.exchange(port: port, request: missing)), 411)

        let oversizedHeader = "GET /health HTTP/1.1\r\nHost: 127.0.0.1:\(port)\r\nX-Pad: \(String(repeating: "a", count: 9_000))\r\n\r\n"
        XCTAssertEqual(RawHTTP.status(RawHTTP.exchange(port: port, request: oversizedHeader)), 431)

        XCTAssertEqual(RawHTTP.status(RawHTTP.exchange(port: port, request: "GET /health HTTP/1.1\r\nHost: 127.0.0.1:\(port)\r\n\r\n")), 200)
        XCTAssertEqual(counter.value, 0)
    }

    func testValidatorRejectionsReachTheWireWithoutDeliveringEvents() throws {
        let counter = EventCounter()
        let (server, port) = try ServerHarness.start(for: self) { _, _ in counter.increment() }
        defer { server.stop() }
        let body = #"{"hook_event_name":"stop","session_id":"s"}"#

        XCTAssertEqual(RawHTTP.status(RawHTTP.exchange(port: port, request: RawHTTP.post(port: port, path: "/v1/hooks/cursor", body: body, extraHeaders: ["Origin": "http://evil.example"]))), 403)
        XCTAssertEqual(RawHTTP.status(RawHTTP.exchange(port: port, request: RawHTTP.post(port: port, path: "/v1/hooks/cursor", body: body, host: "evil.example"))), 403)
        XCTAssertEqual(RawHTTP.status(RawHTTP.exchange(port: port, request: RawHTTP.post(port: port, path: "/v1/hooks/cursor", body: body, contentType: "text/plain"))), 415)
        XCTAssertEqual(RawHTTP.status(RawHTTP.exchange(port: port, request: RawHTTP.post(port: port, path: "/v1/hooks/cursor", body: "{broken"))), 400)
        XCTAssertEqual(RawHTTP.status(RawHTTP.exchange(port: port, request: RawHTTP.post(port: port, path: "/v1/unknown", body: body))), 404)
        XCTAssertEqual(RawHTTP.status(RawHTTP.exchange(port: port, request: "GET /v1/hooks/cursor HTTP/1.1\r\nHost: 127.0.0.1:\(port)\r\n\r\n")), 405)
        XCTAssertEqual(RawHTTP.status(RawHTTP.exchange(port: port, request: "GET /health HTTP/1.1\r\nHost: 127.0.0.1:\(port)\r\nOrigin: http://x\r\n\r\n")), 403)
        XCTAssertEqual(counter.value, 0)

        XCTAssertEqual(RawHTTP.status(RawHTTP.exchange(port: port, request: RawHTTP.post(port: port, path: "/v1/hooks/cursor", body: body, host: "localhost:\(port)"))), 200)
        XCTAssertEqual(counter.value, 1)
    }

    func testIdleConnectionIsClosedAfterTimeout() throws {
        let (server, port) = try ServerHarness.start(for: self, idleTimeout: 0.2) { _, _ in }
        defer { server.stop() }

        let response = RawHTTP.exchange(port: port, request: "POST /v1/events HTTP/1.1\r\nHost: 127.0.0.1:\(port)\r\n")
        XCTAssertEqual(RawHTTP.status(response), 408)
        waitUntil("conexão liberada") { server.activeConnectionCount == 0 }
    }

    func testSlowSenderCannotKeepAConnectionPastTheDeadline() throws {
        let (server, port) = try ServerHarness.start(for: self, idleTimeout: 0.3) { _, _ in }
        defer { server.stop() }

        let descriptor = try RawHTTP.connect(port: port)
        defer { close(descriptor) }
        var noSigPipe: Int32 = 1
        setsockopt(descriptor, SOL_SOCKET, SO_NOSIGPIPE, &noSigPipe, socklen_t(MemoryLayout<Int32>.size))
        let started = Date()
        for byte in Array("POST /v1/events HTTP/1.1\r\nHost: 127.0.0.1:\(port)\r\n".utf8).prefix(30) {
            var value = byte
            if send(descriptor, &value, 1, 0) < 0 || Date().timeIntervalSince(started) > 1 {
                break
            }
            Thread.sleep(forTimeInterval: 0.05)
        }
        var buffer = [UInt8](repeating: 0, count: 256)
        let count = recv(descriptor, &buffer, buffer.count, 0)
        XCTAssertGreaterThan(count, 0)
        XCTAssertTrue(String(decoding: buffer.prefix(max(count, 0)), as: UTF8.self).hasPrefix("HTTP/1.1 408"))
        waitUntil("conexão liberada") { server.activeConnectionCount == 0 }
    }

    func testDefaultIdleTimeoutIsShortButNotAggressive() {
        XCTAssertGreaterThanOrEqual(LocalHTTPServer.defaultIdleTimeout, 1)
        XCTAssertLessThanOrEqual(LocalHTTPServer.defaultIdleTimeout, 10)
    }

    func testConnectionLimitReturnsServiceUnavailable() throws {
        let (server, port) = try ServerHarness.start(for: self) { _, _ in }
        defer { server.stop() }

        let held = try (0..<LocalHTTPServer.maxConnections).map { _ in try RawHTTP.connect(port: port) }
        defer { held.forEach { close($0) } }
        waitUntil("servidor aceitou as conexões") { server.activeConnectionCount == LocalHTTPServer.maxConnections }

        let rejected = RawHTTP.exchange(port: port, request: "GET /health HTTP/1.1\r\nHost: 127.0.0.1:\(port)\r\n\r\n")
        XCTAssertEqual(RawHTTP.status(rejected), 503)
    }

    func testBindFailureIsReportedThroughState() throws {
        let occupied = try RawHTTP.occupyPort()
        defer { close(occupied.descriptor) }

        let server = LocalHTTPServer(port: occupied.port, retryDelay: 0.05)
        let failed = expectation(description: "failed")
        server.onStateChange = { state in
            if case .failed = state {
                failed.fulfill()
            }
        }
        try server.start()
        defer { server.stop() }

        wait(for: [failed], timeout: 5)
        XCTAssertFalse(server.isRunning)
        guard case .failed = server.state else {
            return XCTFail("esperava estado failed")
        }
    }

    func testStateTransitionsAndRestartOnSamePort() throws {
        let history = StateHistory()
        let running = expectation(description: "running")
        let server = LocalHTTPServer(port: 0)
        server.onStateChange = { state in
            history.append(state)
            if state == .running {
                running.fulfill()
            }
        }
        XCTAssertEqual(server.state, .stopped)
        try server.start()
        try server.start()
        wait(for: [running], timeout: 5)
        XCTAssertTrue(server.isRunning)
        XCTAssertNotEqual(server.port, 0)

        server.stop()
        XCTAssertEqual(server.state, .stopped)
        XCTAssertFalse(server.isRunning)
        XCTAssertEqual(history.values, [.starting, .running, .stopped])
    }

    private func hookRequest(port: UInt16, path: String, body: String, completion: @escaping @Sendable (Int?) -> Void) {
        var request = URLRequest(url: URL(string: "http://127.0.0.1:\(port)\(path)")!)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("starkbar", forHTTPHeaderField: "X-StarkBar-Hook")
        request.httpBody = Data(body.utf8)
        URLSession.shared.dataTask(with: request) { _, response, error in
            XCTAssertNil(error)
            completion((response as? HTTPURLResponse)?.statusCode)
        }.resume()
    }
}
