import Foundation

struct CodexNotifyDocument {
    static let ownershipMarker = "# starkbar:notify"

    struct Assignment: Equatable {
        var replacementRange: Range<Int>
        var removalRange: Range<Int>
        var command: [String]?
        var hasOwnershipMarker: Bool
    }

    enum ParseError: Error, Equatable {
        case malformed
    }

    private(set) var bytes: [UInt8]
    private(set) var assignments: [Assignment] = []
    private(set) var topLevelEnd: Int

    init(text: String) throws {
        bytes = Array(text.utf8)
        topLevelEnd = bytes.count
        try scanTopLevel()
    }

    var text: String {
        String(decoding: bytes, as: UTF8.self)
    }

    var notifyAssignment: Assignment? {
        assignments.first
    }

    func inserting(command: [String]) -> String {
        let block = Self.ownershipMarker + "\n" + "notify = " + Self.render(command) + "\n"
        var prefix = ""
        var suffix = ""
        if topLevelEnd < bytes.count {
            suffix = "\n"
        } else if !bytes.isEmpty {
            prefix = bytes[bytes.count - 1] == Self.newline ? "\n" : "\n\n"
        }
        var result = bytes
        result.insert(contentsOf: Array((prefix + block + suffix).utf8), at: topLevelEnd)
        return String(decoding: result, as: UTF8.self)
    }

    func replacing(_ assignment: Assignment, with command: [String]) -> String {
        let block = Self.ownershipMarker + "\n" + "notify = " + Self.render(command) + "\n"
        var result = bytes
        result.replaceSubrange(assignment.replacementRange, with: Array(block.utf8))
        return String(decoding: result, as: UTF8.self)
    }

    func removing(_ assignment: Assignment) -> String {
        var result = bytes
        result.removeSubrange(assignment.removalRange)
        return String(decoding: result, as: UTF8.self)
    }

    static func render(_ command: [String]) -> String {
        "[" + command.map(renderString).joined(separator: ", ") + "]"
    }

    static func renderString(_ value: String) -> String {
        var escaped = ""
        for scalar in value.unicodeScalars {
            switch scalar {
            case "\\":
                escaped += "\\\\"
            case "\"":
                escaped += "\\\""
            case "\n":
                escaped += "\\n"
            case "\t":
                escaped += "\\t"
            case "\r":
                escaped += "\\r"
            default:
                escaped.unicodeScalars.append(scalar)
            }
        }
        return "\"" + escaped + "\""
    }

    private static let newline = UInt8(ascii: "\n")
    private static let carriageReturn = UInt8(ascii: "\r")
    private static let space = UInt8(ascii: " ")
    private static let tab = UInt8(ascii: "\t")
    private static let hash = UInt8(ascii: "#")
    private static let doubleQuote = UInt8(ascii: "\"")
    private static let singleQuote = UInt8(ascii: "'")
    private static let backslash = UInt8(ascii: "\\")
    private static let openBracket = UInt8(ascii: "[")
    private static let closeBracket = UInt8(ascii: "]")
    private static let openBrace = UInt8(ascii: "{")
    private static let closeBrace = UInt8(ascii: "}")
    private static let equals = UInt8(ascii: "=")
    private static let comma = UInt8(ascii: ",")

    private static func isWhitespace(_ byte: UInt8) -> Bool {
        byte == space || byte == tab || byte == carriageReturn
    }

    private static func lineStart(before index: Int, in bytes: [UInt8]) -> Int {
        var start = index
        while start > 0, bytes[start - 1] != newline {
            start -= 1
        }
        return start
    }

    private mutating func scanTopLevel() throws {
        var index = 0
        let count = bytes.count
        while index < count {
            let byte = bytes[index]
            if Self.isWhitespace(byte) || byte == Self.newline {
                index += 1
                continue
            }
            if byte == Self.hash {
                index = Self.endOfLine(from: index, in: bytes)
                continue
            }
            if byte == Self.openBracket {
                topLevelEnd = Self.lineStart(before: index, in: bytes)
                return
            }
            let statementStart = index
            let equalsIndex = try Self.findEquals(from: index, in: bytes)
            let keyText = String(decoding: bytes[statementStart..<equalsIndex], as: UTF8.self)
                .trimmingCharacters(in: .whitespaces)
            let valueStart = equalsIndex + 1
            let valueEnd = try Self.skipValue(from: valueStart, in: bytes)
            let statementEnd = valueEnd < count ? valueEnd + 1 : count
            if Self.isNotifyKey(keyText) {
                let command = Self.parseStringArray(from: valueStart, to: valueEnd, in: bytes)
                var removalStart = Self.lineStart(before: statementStart, in: bytes)
                var hasMarker = false
                if removalStart > 0 {
                    let previousStart = Self.lineStart(before: removalStart - 1, in: bytes)
                    let previousLine = String(decoding: bytes[previousStart..<(removalStart - 1)], as: UTF8.self)
                        .trimmingCharacters(in: .whitespacesAndNewlines)
                    if previousLine == Self.ownershipMarker {
                        removalStart = previousStart
                        hasMarker = true
                    }
                }
                var paddedStart = removalStart
                var paddedEnd = statementEnd
                if statementEnd < count {
                    let nextLineEnd = Self.endOfLine(from: statementEnd, in: bytes)
                    if bytes[statementEnd..<nextLineEnd].allSatisfy(Self.isWhitespace), nextLineEnd < count {
                        paddedEnd = nextLineEnd + 1
                    }
                } else if paddedStart > 0 {
                    let previousStart = Self.lineStart(before: paddedStart - 1, in: bytes)
                    if bytes[previousStart..<(paddedStart - 1)].allSatisfy(Self.isWhitespace) {
                        paddedStart = previousStart
                    }
                }
                assignments.append(Assignment(
                    replacementRange: removalStart..<statementEnd,
                    removalRange: paddedStart..<paddedEnd,
                    command: command,
                    hasOwnershipMarker: hasMarker
                ))
            }
            index = statementEnd
        }
    }

    private static func isNotifyKey(_ key: String) -> Bool {
        key == "notify" || key == "\"notify\"" || key == "'notify'"
    }

    private static func endOfLine(from start: Int, in bytes: [UInt8]) -> Int {
        var index = start
        while index < bytes.count, bytes[index] != newline {
            index += 1
        }
        return index
    }

    private static func findEquals(from start: Int, in bytes: [UInt8]) throws -> Int {
        var index = start
        while index < bytes.count, bytes[index] != newline {
            let byte = bytes[index]
            if byte == doubleQuote || byte == singleQuote {
                index = try skipQuoted(from: index, in: bytes, singleLine: true)
                continue
            }
            if byte == equals {
                return index
            }
            index += 1
        }
        throw ParseError.malformed
    }

    private static func skipQuoted(from start: Int, in bytes: [UInt8], singleLine: Bool) throws -> Int {
        let quote = bytes[start]
        let isMultiline = !singleLine
            && start + 2 < bytes.count
            && bytes[start + 1] == quote
            && bytes[start + 2] == quote
        if isMultiline {
            var index = start + 3
            while index < bytes.count {
                if quote == doubleQuote, bytes[index] == backslash {
                    index += 2
                    continue
                }
                if index + 2 < bytes.count, bytes[index] == quote, bytes[index + 1] == quote, bytes[index + 2] == quote {
                    return index + 3
                }
                index += 1
            }
            throw ParseError.malformed
        }
        var index = start + 1
        while index < bytes.count {
            let byte = bytes[index]
            if byte == newline {
                throw ParseError.malformed
            }
            if quote == doubleQuote, byte == backslash {
                index += 2
                continue
            }
            if byte == quote {
                return index + 1
            }
            index += 1
        }
        throw ParseError.malformed
    }

    private static func skipValue(from start: Int, in bytes: [UInt8]) throws -> Int {
        var index = start
        var depth = 0
        while index < bytes.count {
            let byte = bytes[index]
            if byte == doubleQuote || byte == singleQuote {
                let isTriple = index + 2 < bytes.count && bytes[index + 1] == byte && bytes[index + 2] == byte
                index = try skipQuoted(from: index, in: bytes, singleLine: !isTriple)
                continue
            }
            if byte == hash {
                index = endOfLine(from: index, in: bytes)
                continue
            }
            if byte == openBracket || byte == openBrace {
                depth += 1
            } else if byte == closeBracket || byte == closeBrace {
                depth -= 1
                if depth < 0 {
                    throw ParseError.malformed
                }
            } else if byte == newline, depth == 0 {
                return index
            }
            index += 1
        }
        if depth != 0 {
            throw ParseError.malformed
        }
        return index
    }

    private static func parseStringArray(from start: Int, to end: Int, in bytes: [UInt8]) -> [String]? {
        var index = start
        func skipTrivia() {
            while index < end {
                let byte = bytes[index]
                if isWhitespace(byte) || byte == newline {
                    index += 1
                } else if byte == hash {
                    index = endOfLine(from: index, in: bytes)
                } else {
                    break
                }
            }
        }
        skipTrivia()
        guard index < end, bytes[index] == openBracket else {
            return nil
        }
        index += 1
        var values: [String] = []
        while true {
            skipTrivia()
            guard index < end else {
                return nil
            }
            let byte = bytes[index]
            if byte == closeBracket {
                return values
            }
            if byte == comma {
                index += 1
                continue
            }
            guard byte == doubleQuote || byte == singleQuote,
                  let (value, next) = parseString(from: index, in: bytes, limit: end) else {
                return nil
            }
            values.append(value)
            index = next
        }
    }

    private static func parseString(from start: Int, in bytes: [UInt8], limit: Int) -> (String, Int)? {
        let quote = bytes[start]
        if start + 2 < limit, bytes[start + 1] == quote, bytes[start + 2] == quote {
            return nil
        }
        var index = start + 1
        var collected: [UInt8] = []
        while index < limit {
            let byte = bytes[index]
            if byte == quote {
                return (String(decoding: collected, as: UTF8.self), index + 1)
            }
            if quote == doubleQuote, byte == backslash {
                guard index + 1 < limit else {
                    return nil
                }
                switch bytes[index + 1] {
                case UInt8(ascii: "n"):
                    collected.append(newline)
                case UInt8(ascii: "t"):
                    collected.append(tab)
                case UInt8(ascii: "r"):
                    collected.append(carriageReturn)
                case doubleQuote:
                    collected.append(doubleQuote)
                case backslash:
                    collected.append(backslash)
                default:
                    return nil
                }
                index += 2
                continue
            }
            collected.append(byte)
            index += 1
        }
        return nil
    }
}
