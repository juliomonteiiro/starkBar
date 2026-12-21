import Darwin
import Network
import XCTest
@testable import StarkBarCore

final class LocalHTTPServerRobustnessTests: XCTestCase {
    func testHealthAnswersWithAClosedJSONBodyAndOnlyToGet() throws {
        let (_, port) = try ServerHarness.start(for: self)

        let response = RawHTTP.exchange(port: port, request: RawHTTP.get(port: port, path: "/health"))
        XCTAssertEqual(RawHTTP.status(response), 200)
        XCTAssertEqual(RawHTTP.body(response), #"{"ok":true,"service":"starkbar"}"#)
        XCTAssertTrue(response.contains("Content-Type: application/json"))
        XCTAssertTrue(response.contains("Connection: close"))

        let wrongMethod = RawHTTP.post(port: port, path: "/health", body: "{}")
        XCTAssertEqual(RawHTTP.status(RawHTTP.exchange(port: port, request: wrongMethod)), 405)
    }

    func testListenerIsRestrictedToTheLoopbackEndpoint() throws {
        let (server, port) = try ServerHarness.start(for: self)
        let endpoint = try XCTUnwrap(server.listenEndpoint)
        guard case .hostPort(let host, _) = endpoint else {
            return XCTFail("esperava host e porta, veio \(endpoint)")
        }
        XCTAssertEqual("\(host)", LocalHTTPServer.loopbackHost)
        XCTAssertEqual(LocalHTTPServer.loopbackHost, "127.0.0.1")
        XCTAssertNotEqual(port, 0)
    }

    func testListenerRefusesConnectionsOnNonLoopbackAddresses() throws {
        let candidate = RawHTTP.nonLoopbackIPv4Address()
        try XCTSkipUnless(candidate != nil, "sem interface de rede não loopback")
        let address = try XCTUnwrap(candidate)
        let (_, port) = try ServerHarness.start(for: self)

        XCTAssertNoThrow(try RawHTTP.connect(port: port, host: "127.0.0.1").close())
        XCTAssertThrowsError(try RawHTTP.connect(port: port, host: address)) {
            XCTAssertEqual(($0 as? POSIXError)?.code, .ECONNREFUSED, "o servidor não pode aceitar em \(address)")
        }
    }

    func testStopStartStopCyclesPublishEveryStateAndKeepServing() throws {
        let history = StateHistory()
        let server = LocalHTTPServer(port: 0)
        addTeardownBlock { server.stop() }
        server.onStateChange = { history.append($0) }
        let counter = EventCounter()
        server.onEvent = { _, _ in counter.increment() }

        for expectedCount in 1...2 {
            try server.start()
            waitUntil("servidor em execução") { server.isRunning }
            let port = server.port
            XCTAssertNotEqual(port, 0)
            let body = #"{"hook_event_name":"stop","session_id":"s"}"#
            XCTAssertEqual(RawHTTP.status(RawHTTP.exchange(port: port, request: RawHTTP.post(port: port, path: "/v1/hooks/cursor", body: body))), 200)
            XCTAssertEqual(counter.value, expectedCount)

            server.stop()
            XCTAssertEqual(server.state, .stopped)
            XCTAssertNil(server.listenEndpoint)
            waitUntil("porta fechada depois do stop") { RawHTTP.refusesConnections(port: port) }
        }
        XCTAssertEqual(history.values, [.starting, .running, .stopped, .starting, .running, .stopped])
    }

    func testStopWhileStartingNeverLeavesARunningListener() throws {
        let server = LocalHTTPServer(port: 0)
        addTeardownBlock { server.stop() }
        try server.start()
        server.stop()
        XCTAssertEqual(server.state, .stopped)
        let settled = expectation(description: "estado continua parado")
        settled.isInverted = true
        server.onStateChange = { _ in settled.fulfill() }
        wait(for: [settled], timeout: 0.3)
        XCTAssertEqual(server.state, .stopped)
        XCTAssertNil(server.listenEndpoint)
    }

    func testBusyPortFailsAndStartsAfterTheOccupantLeaves() throws {
        let occupied = try RawHTTP.occupyPort()
        var occupantOpen = true
        defer {
            if occupantOpen { close(occupied.descriptor) }
        }
        let server = LocalHTTPServer(port: occupied.port, retryDelay: 0.05)
        addTeardownBlock { server.stop() }
        let failed = expectation(description: "falhou")
        server.onStateChange = { state in
            if case .failed = state {
                failed.fulfill()
            }
        }
        try server.start()
        wait(for: [failed], timeout: 5)
        XCTAssertFalse(server.isRunning)

        close(occupied.descriptor)
        occupantOpen = false
        server.stop()
        XCTAssertEqual(server.state, .stopped)
        server.onStateChange = nil
        try server.start()
        waitUntil("servidor assumiu a porta liberada") { server.isRunning }
        XCTAssertEqual(server.port, occupied.port)
    }

    func testEphemeralPortIsReadBackFromTheListener() throws {
        let (server, port) = try ServerHarness.start(for: self)
        XCTAssertEqual(server.port, port)
        XCTAssertGreaterThan(port, 1_023)
    }

    func testBodySentInSmallFragmentsIsDeliveredOnce() throws {
        let received = expectation(description: "evento")
        received.assertForOverFulfill = true
        let (_, port) = try ServerHarness.start(for: self) { source, data in
            XCTAssertEqual(source, .claudeCode)
            XCTAssertEqual(String(data: data, encoding: .utf8), #"{"hook_event_name":"Stop","session_id":"fragmented"}"#)
            received.fulfill()
        }
        let request = RawHTTP.post(port: port, path: "/v1/hooks/claude", body: #"{"hook_event_name":"Stop","session_id":"fragmented"}"#)
        let chunks = stride(from: 0, to: request.count, by: 9).map { start -> String in
            let from = request.index(request.startIndex, offsetBy: start)
            let to = request.index(from, offsetBy: min(9, request.count - start))
            return String(request[from..<to])
        }
        XCTAssertGreaterThan(chunks.count, 5)

        let response = RawHTTP.exchange(port: port, request: request, chunks: chunks)
        XCTAssertEqual(RawHTTP.status(response), 200)
        wait(for: [received], timeout: 5)
    }

    func testConnectionClosedBeforeTheBodyIsCompleteDeliversNothing() throws {
        let counter = EventCounter()
        let (server, port) = try ServerHarness.start(for: self) { _, _ in counter.increment() }
        let truncated = "POST /v1/hooks/cursor HTTP/1.1\r\nHost: 127.0.0.1:\(port)\r\nContent-Type: application/json\r\nX-StarkBar-Hook: starkbar\r\nContent-Length: 100\r\n\r\n{\"hook_event_name\":"

        let response = RawHTTP.exchange(port: port, request: truncated, halfClose: true)
        XCTAssertEqual(RawHTTP.status(response), 400)

        let abrupt = try RawHTTP.connect(port: port)
        _ = truncated.withCString { send(abrupt, $0, strlen($0), 0) }
        close(abrupt)

        waitUntil("conexões liberadas") { server.activeConnectionCount == 0 }
        XCTAssertEqual(counter.value, 0)
        XCTAssertEqual(RawHTTP.status(RawHTTP.exchange(port: port, request: RawHTTP.get(port: port, path: "/health"))), 200)
    }

    func testConnectionCounterReturnsToZeroAfterEveryExchange() throws {
        let (server, port) = try ServerHarness.start(for: self)
        for _ in 0..<5 {
            _ = RawHTTP.exchange(port: port, request: RawHTTP.get(port: port, path: "/health"))
        }
        waitUntil("conexões liberadas") { server.activeConnectionCount == 0 }
    }
}

private extension Int32 {
    func close() {
        Darwin.close(self)
    }
}
