import Foundation

enum HTTPParseError: Error, Equatable {
    case malformed
    case headerTooLarge
    case invalidContentLength
    case duplicateHeader
    case lengthRequired
    case payloadTooLarge
    case unsupportedTransferEncoding

    var status: Int {
        switch self {
        case .malformed, .invalidContentLength, .duplicateHeader, .unsupportedTransferEncoding:
            return 400
        case .lengthRequired:
            return 411
        case .payloadTooLarge:
            return 413
        case .headerTooLarge:
            return 431
        }
    }
}

enum HTTPParseResult: Equatable {
    case incomplete
    case request(HTTPRequest)
    case failure(HTTPParseError)
}

struct HTTPRequest: Equatable {
    static let maxHeaderBytes = 8_192

    var method: String
    var path: String
    var headers: [String: String]
    var body: Data

    func header(_ name: String) -> String? {
        headers[name.lowercased()]
    }

    static func parse(_ data: Data, maxBodyBytes: Int = RequestValidator.maxBodyBytes) -> HTTPParseResult {
        let terminator = Data("\r\n\r\n".utf8)
        guard let headerRange = data.range(of: terminator) else {
            return data.count > maxHeaderBytes ? .failure(.headerTooLarge) : .incomplete
        }
        let headerLength = data.distance(from: data.startIndex, to: headerRange.lowerBound)
        guard headerLength <= maxHeaderBytes else {
            return .failure(.headerTooLarge)
        }

        let headerData = data.subdata(in: data.startIndex..<headerRange.lowerBound)
        guard let headerText = String(data: headerData, encoding: .utf8) else {
            return .failure(.malformed)
        }

        let lines = headerText.components(separatedBy: "\r\n")
        let requestParts = lines[0].split(separator: " ", omittingEmptySubsequences: true)
        guard requestParts.count == 3, requestParts[2].hasPrefix("HTTP/1.") else {
            return .failure(.malformed)
        }

        var headers: [String: String] = [:]
        var contentLengthValue: String?
        for line in lines.dropFirst() {
            guard let colon = line.firstIndex(of: ":"), colon != line.startIndex else {
                return .failure(.malformed)
            }
            let name = line[..<colon].lowercased()
            let value = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
            if name.contains(" ") || name.contains("\t") {
                return .failure(.malformed)
            }
            if name == "content-length" {
                guard contentLengthValue == nil else {
                    return .failure(.duplicateHeader)
                }
                contentLengthValue = value
                continue
            }
            if name == "transfer-encoding" {
                return .failure(.unsupportedTransferEncoding)
            }
            if headers[name] != nil, ["host", "content-type", "origin", "x-starkbar-hook"].contains(name) {
                return .failure(.duplicateHeader)
            }
            headers[name] = value
        }

        let method = String(requestParts[0])
        let contentLength: Int
        if let contentLengthValue {
            guard let parsed = parseContentLength(contentLengthValue) else {
                return .failure(.invalidContentLength)
            }
            contentLength = parsed
        } else if method.uppercased() == "POST" || method.uppercased() == "PUT" {
            return .failure(.lengthRequired)
        } else {
            contentLength = 0
        }

        guard contentLength <= maxBodyBytes else {
            return .failure(.payloadTooLarge)
        }

        let bodyStart = headerRange.upperBound
        let available = data.distance(from: bodyStart, to: data.endIndex)
        guard available >= contentLength else {
            return .incomplete
        }

        let body = data.subdata(in: bodyStart..<data.index(bodyStart, offsetBy: contentLength))
        let rawPath = String(requestParts[1])
        let path = rawPath.split(separator: "?", maxSplits: 1, omittingEmptySubsequences: false).first.map(String.init) ?? rawPath
        return .request(HTTPRequest(method: method, path: path, headers: headers, body: body))
    }

    private static func parseContentLength(_ value: String) -> Int? {
        guard !value.isEmpty, value.count <= 10, value.utf8.allSatisfy({ $0 >= 0x30 && $0 <= 0x39 }) else {
            return nil
        }
        return Int(value)
    }
}
