import Foundation

enum RequestValidationError: Error, Equatable {
    case unsupportedMethod
    case unsupportedPath
    case forbiddenHost
    case forbiddenOrigin
    case missingHookHeader
    case unsupportedContentType
    case payloadTooLarge
    case emptyBody
    case invalidJSON

    var status: Int {
        switch self {
        case .unsupportedMethod: return 405
        case .unsupportedPath: return 404
        case .forbiddenHost, .forbiddenOrigin, .missingHookHeader: return 403
        case .unsupportedContentType: return 415
        case .payloadTooLarge: return 413
        case .emptyBody, .invalidJSON: return 400
        }
    }
}

struct ValidatedHookRequest: Equatable {
    var source: AgentSource
    var body: Data
}

enum ValidatedRoute: Equatable {
    case health
    case hook(ValidatedHookRequest)
}

enum RequestValidator {
    static let maxBodyBytes = 2_097_152
    static let hookHeaderName = "X-StarkBar-Hook"
    static let hookHeaderValue = "starkbar"

    static func validate(_ request: HTTPRequest, port: UInt16) throws -> ValidatedRoute {
        let isHealth = request.path == "/health"
        let expectedMethod = isHealth ? "GET" : "POST"
        guard request.method.uppercased() == expectedMethod else {
            throw RequestValidationError.unsupportedMethod
        }

        let source = try source(forPath: request.path)

        guard request.header("origin") == nil else {
            throw RequestValidationError.forbiddenOrigin
        }
        guard isAllowedHost(request.header("host"), port: port) else {
            throw RequestValidationError.forbiddenHost
        }

        if isHealth {
            return .health
        }

        guard request.header(hookHeaderName)?.lowercased() == hookHeaderValue else {
            throw RequestValidationError.missingHookHeader
        }
        guard isJSONContentType(request.header("content-type")) else {
            throw RequestValidationError.unsupportedContentType
        }
        guard request.body.count <= maxBodyBytes else {
            throw RequestValidationError.payloadTooLarge
        }
        guard !request.body.isEmpty else {
            throw RequestValidationError.emptyBody
        }
        guard (try? JSONSerialization.jsonObject(with: request.body)) is [String: Any] else {
            throw RequestValidationError.invalidJSON
        }
        guard let source else {
            throw RequestValidationError.unsupportedPath
        }
        return .hook(ValidatedHookRequest(source: source, body: request.body))
    }

    private static func source(forPath path: String) throws -> AgentSource? {
        if path == "/health" {
            return nil
        }
        guard let source = AgentCatalog.source(forRoute: path) else {
            throw RequestValidationError.unsupportedPath
        }
        return source
    }

    static func isAllowedHost(_ host: String?, port: UInt16) -> Bool {
        guard let host = host?.lowercased() else {
            return false
        }
        return host == "127.0.0.1:\(port)" || host == "localhost:\(port)"
    }

    static func isJSONContentType(_ value: String?) -> Bool {
        guard let value else {
            return false
        }
        let mediaType = value.split(separator: ";", maxSplits: 1).first.map {
            $0.trimmingCharacters(in: .whitespaces).lowercased()
        }
        return mediaType == "application/json"
    }
}
