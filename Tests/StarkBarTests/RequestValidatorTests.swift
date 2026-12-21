import XCTest
@testable import StarkBarCore

final class RequestValidatorTests: XCTestCase {
    private let port: UInt16 = 53_777

    private func request(
        method: String = "POST",
        path: String = "/v1/hooks/cursor",
        headers: [String: String]? = nil,
        body: String = #"{"hook_event_name":"stop"}"#
    ) -> HTTPRequest {
        let defaults = [
            "host": "127.0.0.1:53777",
            "content-type": "application/json",
            "x-starkbar-hook": "starkbar"
        ]
        return HTTPRequest(method: method, path: path, headers: headers ?? defaults, body: Data(body.utf8))
    }

    private func validate(_ request: HTTPRequest) -> RequestValidationError? {
        do {
            _ = try RequestValidator.validate(request, port: port)
            return nil
        } catch {
            return error as? RequestValidationError
        }
    }

    func testAcceptsValidHookRequests() throws {
        for (path, source) in [("/v1/hooks/claude", AgentSource.claudeCode), ("/v1/hooks/cursor", .cursor), ("/v1/events", .simulator)] {
            let route = try RequestValidator.validate(request(path: path), port: port)
            guard case .hook(let hook) = route else {
                return XCTFail("esperava hook")
            }
            XCTAssertEqual(hook.source, source)
        }
    }

    func testAcceptsLocalhostHostAndJSONCharset() throws {
        var headers = ["host": "LocalHost:53777", "content-type": "Application/JSON; charset=utf-8", "x-starkbar-hook": "starkbar"]
        XCTAssertNil(validate(request(headers: headers)))
        headers["host"] = "127.0.0.1:53777"
        XCTAssertNil(validate(request(headers: headers)))
    }

    func testRejectsWrongMethodAndPathBeforeLookingAtBody() {
        XCTAssertEqual(validate(request(method: "GET")), .unsupportedMethod)
        XCTAssertEqual(validate(request(method: "POST", path: "/health")), .unsupportedMethod)
        XCTAssertEqual(validate(request(path: "/nope", body: "not json")), .unsupportedPath)
    }

    func testRejectsAnyOrigin() {
        var headers = ["host": "127.0.0.1:53777", "content-type": "application/json", "x-starkbar-hook": "starkbar", "origin": "http://evil.example"]
        XCTAssertEqual(validate(request(headers: headers)), .forbiddenOrigin)
        headers["origin"] = "null"
        XCTAssertEqual(validate(request(headers: headers)), .forbiddenOrigin)
    }

    func testRejectsWrongOrMissingHost() {
        for host in [nil, "evil.example:53777", "127.0.0.1:1", "127.0.0.1", "localhost", "127.0.0.1:53777.evil.example"] {
            var headers = ["content-type": "application/json", "x-starkbar-hook": "starkbar"]
            headers["host"] = host
            XCTAssertEqual(validate(request(headers: headers)), .forbiddenHost, "host \(host ?? "nil")")
        }
    }

    func testRequiresHookHeader() {
        let missing = ["host": "127.0.0.1:53777", "content-type": "application/json"]
        XCTAssertEqual(validate(request(headers: missing)), .missingHookHeader)
        let wrong = missing.merging(["x-starkbar-hook": "other"]) { $1 }
        XCTAssertEqual(validate(request(headers: wrong)), .missingHookHeader)
        XCTAssertEqual(validate(request(path: "/v1/events", headers: missing)), .missingHookHeader)
    }

    func testRequiresJSONContentType() {
        for value in [nil, "text/plain", "application/x-www-form-urlencoded", "application/jsonx"] {
            var headers = ["host": "127.0.0.1:53777", "x-starkbar-hook": "starkbar"]
            headers["content-type"] = value
            XCTAssertEqual(validate(request(headers: headers)), .unsupportedContentType, "tipo \(value ?? "nil")")
        }
    }

    func testRejectsEmptyOversizedAndInvalidBodies() {
        XCTAssertEqual(validate(request(body: "")), .emptyBody)
        XCTAssertEqual(validate(request(body: "{broken")), .invalidJSON)
        XCTAssertEqual(validate(request(body: "[1,2]")), .invalidJSON)
        XCTAssertEqual(validate(request(body: "42")), .invalidJSON)
        let big = HTTPRequest(
            method: "POST",
            path: "/v1/events",
            headers: ["host": "127.0.0.1:53777", "content-type": "application/json", "x-starkbar-hook": "starkbar"],
            body: Data(count: RequestValidator.maxBodyBytes + 1)
        )
        XCTAssertEqual(validate(big), .payloadTooLarge)
    }

    func testHealthOnlyNeedsLocalHostAndNoOrigin() throws {
        let health = HTTPRequest(method: "GET", path: "/health", headers: ["host": "127.0.0.1:53777"], body: Data())
        XCTAssertEqual(try RequestValidator.validate(health, port: port), .health)

        var withOrigin = health
        withOrigin.headers["origin"] = "http://evil.example"
        XCTAssertEqual(validate(withOrigin), .forbiddenOrigin)
        var wrongHost = health
        wrongHost.headers["host"] = "evil.example"
        XCTAssertEqual(validate(wrongHost), .forbiddenHost)
    }

    func testStatusCodesMatchFailures() {
        XCTAssertEqual(RequestValidationError.unsupportedMethod.status, 405)
        XCTAssertEqual(RequestValidationError.unsupportedPath.status, 404)
        XCTAssertEqual(RequestValidationError.forbiddenOrigin.status, 403)
        XCTAssertEqual(RequestValidationError.unsupportedContentType.status, 415)
        XCTAssertEqual(RequestValidationError.payloadTooLarge.status, 413)
        XCTAssertEqual(RequestValidationError.invalidJSON.status, 400)
    }
}
