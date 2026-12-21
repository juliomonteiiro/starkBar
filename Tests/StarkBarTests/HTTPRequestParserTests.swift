import XCTest
@testable import StarkBarCore

final class HTTPRequestParserTests: XCTestCase {
    private func raw(_ lines: [String], body: String = "") -> Data {
        Data((lines.joined(separator: "\r\n") + "\r\n\r\n" + body).utf8)
    }

    private func parse(_ lines: [String], body: String = "") -> HTTPParseResult {
        HTTPRequest.parse(raw(lines, body: body))
    }

    func testParsesCompletePostWithHeadersAndBody() {
        let result = parse([
            "POST /v1/hooks/cursor?x=1 HTTP/1.1",
            "Host: 127.0.0.1:53777",
            "Content-Type: application/json",
            "Content-Length: 2"
        ], body: "{}")

        guard case .request(let request) = result else {
            return XCTFail("esperava requisição completa: \(result)")
        }
        XCTAssertEqual(request.method, "POST")
        XCTAssertEqual(request.path, "/v1/hooks/cursor")
        XCTAssertEqual(request.header("content-type"), "application/json")
        XCTAssertEqual(request.header("HOST"), "127.0.0.1:53777")
        XCTAssertEqual(request.body, Data("{}".utf8))
    }

    func testFragmentedRequestIsIncompleteUntilBodyArrives() {
        let full = raw(["POST /v1/events HTTP/1.1", "Content-Length: 4"], body: "abcd")
        for cut in [5, 20, full.count - 5, full.count - 1] {
            XCTAssertEqual(HTTPRequest.parse(full.prefix(cut)), .incomplete, "corte em \(cut)")
        }
        guard case .request(let request) = HTTPRequest.parse(full) else {
            return XCTFail("esperava requisição completa")
        }
        XCTAssertEqual(request.body, Data("abcd".utf8))
    }

    func testInvalidContentLengthValuesAreRejectedWithoutCrashing() {
        for value in ["-1", "-9223372036854775808", "abc", "1.5", "+5", "", "0x10", "99999999999999999999", " "] {
            let result = parse(["POST /v1/events HTTP/1.1", "Content-Length: \(value)"], body: "{}")
            XCTAssertEqual(result, .failure(.invalidContentLength), "valor \(value)")
        }
    }

    func testDuplicateContentLengthIsRejected() {
        let result = parse(["POST /v1/events HTTP/1.1", "Content-Length: 2", "content-length: 2"], body: "{}")
        XCTAssertEqual(result, .failure(.duplicateHeader))
        XCTAssertEqual(HTTPParseError.duplicateHeader.status, 400)
    }

    func testContentLengthAboveMaximumIsRejectedBeforeReadingBody() {
        let result = parse(["POST /v1/events HTTP/1.1", "Content-Length: \(RequestValidator.maxBodyBytes + 1)"])
        XCTAssertEqual(result, .failure(.payloadTooLarge))
        XCTAssertEqual(HTTPParseError.payloadTooLarge.status, 413)
    }

    func testPostWithoutContentLengthRequiresLength() {
        let result = parse(["POST /v1/events HTTP/1.1", "Host: 127.0.0.1"])
        XCTAssertEqual(result, .failure(.lengthRequired))
        XCTAssertEqual(HTTPParseError.lengthRequired.status, 411)
    }

    func testGetWithoutContentLengthHasEmptyBody() {
        guard case .request(let request) = parse(["GET /health HTTP/1.1", "Host: 127.0.0.1"]) else {
            return XCTFail("esperava requisição completa")
        }
        XCTAssertTrue(request.body.isEmpty)
    }

    func testHeaderLargerThanLimitIsRejected() {
        let padding = String(repeating: "a", count: HTTPRequest.maxHeaderBytes + 10)
        XCTAssertEqual(
            parse(["GET /health HTTP/1.1", "X-Padding: \(padding)"]),
            .failure(.headerTooLarge)
        )
        XCTAssertEqual(
            HTTPRequest.parse(Data(String(repeating: "a", count: HTTPRequest.maxHeaderBytes + 1).utf8)),
            .failure(.headerTooLarge)
        )
        XCTAssertEqual(HTTPParseError.headerTooLarge.status, 431)
    }

    func testMalformedRequestsAreRejected() {
        XCTAssertEqual(parse(["GARBAGE"]), .failure(.malformed))
        XCTAssertEqual(parse(["GET /health HTTP/1.1", "no-colon-here"]), .failure(.malformed))
        XCTAssertEqual(parse(["POST /v1/events HTTP/1.1", "Transfer-Encoding: chunked"]), .failure(.unsupportedTransferEncoding))
        XCTAssertEqual(
            parse(["POST /v1/events HTTP/1.1", "Host: a", "Host: b", "Content-Length: 0"]),
            .failure(.duplicateHeader)
        )
    }

    func testBodyShorterThanDeclaredNeverBuildsInvalidRange() {
        let result = parse(["POST /v1/events HTTP/1.1", "Content-Length: 10"], body: "abc")
        XCTAssertEqual(result, .incomplete)
    }
}
