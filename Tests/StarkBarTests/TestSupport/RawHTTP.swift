import Darwin
import Foundation
import XCTest
@testable import StarkBarCore

final class StateHistory: @unchecked Sendable {
    private let lock = NSLock()
    private var states: [LocalHTTPServerState] = []

    var values: [LocalHTTPServerState] {
        lock.withLock { states }
    }

    func append(_ state: LocalHTTPServerState) {
        lock.withLock { states.append(state) }
    }
}

final class EventCounter: @unchecked Sendable {
    private let lock = NSLock()
    private var count = 0

    var value: Int {
        lock.withLock { count }
    }

    func increment() {
        lock.withLock { count += 1 }
    }
}

enum RawHTTP {
    static func connect(port: UInt16, host: String = "127.0.0.1") throws -> Int32 {
        let descriptor = socket(AF_INET, SOCK_STREAM, 0)
        guard descriptor >= 0 else { throw POSIXError(.EIO) }
        var timeout = timeval(tv_sec: 6, tv_usec: 0)
        setsockopt(descriptor, SOL_SOCKET, SO_RCVTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size))
        var address = sockaddr_in()
        address.sin_family = sa_family_t(AF_INET)
        address.sin_port = port.bigEndian
        address.sin_addr.s_addr = inet_addr(host)
        let result = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                Darwin.connect(descriptor, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        guard result == 0 else {
            close(descriptor)
            throw POSIXError(.ECONNREFUSED)
        }
        return descriptor
    }

    static func refusesConnections(port: UInt16) -> Bool {
        guard let descriptor = try? connect(port: port) else {
            return true
        }
        close(descriptor)
        return false
    }

    static func exchange(port: UInt16, request: String, chunks: [String]? = nil, halfClose: Bool = false) -> String {
        guard let descriptor = try? connect(port: port) else {
            return ""
        }
        defer { close(descriptor) }
        var noDelay: Int32 = 1
        setsockopt(descriptor, IPPROTO_TCP, TCP_NODELAY, &noDelay, socklen_t(MemoryLayout<Int32>.size))
        for piece in chunks ?? [request] {
            let bytes = Array(piece.utf8)
            _ = bytes.withUnsafeBytes { send(descriptor, $0.baseAddress, $0.count, 0) }
        }
        if halfClose {
            shutdown(descriptor, SHUT_WR)
        }

        var response = Data()
        var buffer = [UInt8](repeating: 0, count: 4_096)
        while true {
            let count = recv(descriptor, &buffer, buffer.count, 0)
            if count <= 0 {
                break
            }
            response.append(contentsOf: buffer[0..<count])
        }
        return String(decoding: response, as: UTF8.self)
    }

    static func status(_ response: String) -> Int? {
        let parts = response.split(separator: " ", maxSplits: 2)
        return parts.count >= 2 ? Int(parts[1]) : nil
    }

    static let occupiedPortRange: ClosedRange<UInt16> = 20_000...45_000

    static func occupyPort() throws -> (descriptor: Int32, port: UInt16) {
        for _ in 0..<64 {
            let port = UInt16.random(in: occupiedPortRange)
            if let descriptor = listen(on: port) {
                return (descriptor, port)
            }
        }
        throw POSIXError(.EADDRINUSE)
    }

    private static func listen(on port: UInt16) -> Int32? {
        let descriptor = socket(AF_INET, SOCK_STREAM, 0)
        guard descriptor >= 0 else { return nil }
        var address = sockaddr_in()
        address.sin_family = sa_family_t(AF_INET)
        address.sin_port = port.bigEndian
        address.sin_addr.s_addr = inet_addr("127.0.0.1")
        let bound = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                bind(descriptor, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        guard bound == 0, Darwin.listen(descriptor, 4) == 0 else {
            close(descriptor)
            return nil
        }
        return descriptor
    }
}

extension RawHTTP {
    static func post(
        port: UInt16,
        path: String,
        body: String,
        host: String? = nil,
        contentType: String = "application/json",
        extraHeaders: [String: String] = [:],
        includeHook: Bool = true
    ) -> String {
        var lines = [
            "POST \(path) HTTP/1.1",
            "Host: \(host ?? "127.0.0.1:\(port)")",
            "Content-Type: \(contentType)",
            "Content-Length: \(body.utf8.count)"
        ]
        if includeHook {
            lines.append("X-StarkBar-Hook: starkbar")
        }
        lines += extraHeaders.map { "\($0.key): \($0.value)" }
        return lines.joined(separator: "\r\n") + "\r\n\r\n" + body
    }

    static func get(port: UInt16, path: String) -> String {
        "GET \(path) HTTP/1.1\r\nHost: 127.0.0.1:\(port)\r\n\r\n"
    }

    static func body(_ response: String) -> String {
        response.components(separatedBy: "\r\n\r\n").dropFirst().joined(separator: "\r\n\r\n")
    }

    static func nonLoopbackIPv4Address() -> String? {
        var list: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&list) == 0, let first = list else {
            return nil
        }
        defer { freeifaddrs(list) }
        var cursor: UnsafeMutablePointer<ifaddrs>? = first
        while let entry = cursor?.pointee {
            defer { cursor = entry.ifa_next }
            let flags = Int32(entry.ifa_flags)
            guard flags & IFF_UP != 0, flags & IFF_LOOPBACK == 0,
                  let address = entry.ifa_addr, address.pointee.sa_family == sa_family_t(AF_INET) else {
                continue
            }
            var buffer = [CChar](repeating: 0, count: Int(INET_ADDRSTRLEN))
            var inAddress = address.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { $0.pointee.sin_addr }
            if inet_ntop(AF_INET, &inAddress, &buffer, socklen_t(INET_ADDRSTRLEN)) != nil {
                return String(decoding: buffer.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self)
            }
        }
        return nil
    }
}

enum ServerHarness {
    @discardableResult
    static func start(
        for testCase: XCTestCase,
        idleTimeout: TimeInterval = LocalHTTPServer.defaultIdleTimeout,
        onEvent: @escaping @Sendable (AgentSource, Data) -> Void = { _, _ in }
    ) throws -> (LocalHTTPServer, UInt16) {
        let server = LocalHTTPServer(port: 0, idleTimeout: idleTimeout)
        server.onEvent = onEvent
        let running = testCase.expectation(description: "server running")
        server.onStateChange = { state in
            if state == .running {
                running.fulfill()
            }
        }
        testCase.addTeardownBlock { server.stop() }
        try server.start()
        testCase.wait(for: [running], timeout: 5)
        return (server, server.port)
    }
}
