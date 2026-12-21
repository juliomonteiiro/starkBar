import Foundation

enum PreferencesValidation {
    static let bundleIdentifierLength = 3...155

    static func clamp<Value: BinaryFloatingPoint>(
        _ value: Value,
        to range: ClosedRange<Value>,
        nonFiniteFallback: Value? = nil
    ) -> Value {
        guard value.isFinite else {
            return nonFiniteFallback ?? range.lowerBound
        }
        return min(max(value, range.lowerBound), range.upperBound)
    }

    static func clamp(_ value: Int, to range: ClosedRange<Int>) -> Int {
        min(max(value, range.lowerBound), range.upperBound)
    }

    static let shortcutNameLength = 1...80
    static let tapURLMaximumLength = 2_048

    static func isValidShortcutName(_ text: String) -> Bool {
        guard shortcutNameLength.contains(text.count), text == text.trimmingCharacters(in: .whitespacesAndNewlines), !text.hasPrefix("-") else {
            return false
        }
        let blocked: Set<Unicode.GeneralCategory> = [
            .control, .format, .lineSeparator, .paragraphSeparator, .surrogate, .privateUse, .unassigned
        ]
        return text.unicodeScalars.allSatisfy { !blocked.contains($0.properties.generalCategory) }
    }

    static func sanitizedShortcutName(_ raw: String?) -> String? {
        guard let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines), isValidShortcutName(trimmed) else {
            return nil
        }
        return trimmed
    }

    static func tapURL(from text: String) -> URL? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let separators = CharacterSet.whitespacesAndNewlines.union(.controlCharacters)
        guard !trimmed.isEmpty, trimmed.utf8.count <= tapURLMaximumLength,
              !trimmed.unicodeScalars.contains(where: separators.contains),
              let components = URLComponents(string: trimmed),
              let scheme = components.scheme?.lowercased(), scheme == "http" || scheme == "https",
              let host = components.host, !host.isEmpty,
              let url = components.url else {
            return nil
        }
        return url
    }

    static func sanitizedTapURL(_ raw: String?) -> String? {
        raw.flatMap { tapURL(from: $0) }?.absoluteString
    }

    static func isValidBundleIdentifier(_ text: String) -> Bool {
        guard bundleIdentifierLength.contains(text.utf8.count) else {
            return false
        }
        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-.")
        guard text.unicodeScalars.allSatisfy(allowed.contains) else {
            return false
        }
        let labels = text.split(separator: ".", omittingEmptySubsequences: false)
        return labels.count >= 2 && labels.allSatisfy { !$0.isEmpty }
    }

    static func sanitizedDisplayName(_ raw: String?, maximumLength: Int) -> String? {
        guard let raw else {
            return nil
        }
        let blocked: Set<Unicode.GeneralCategory> = [
            .control, .format, .lineSeparator, .paragraphSeparator, .surrogate, .privateUse, .unassigned
        ]
        var cleaned = String.UnicodeScalarView()
        cleaned.append(contentsOf: raw.unicodeScalars.filter { !blocked.contains($0.properties.generalCategory) })
        let trimmed = String(cleaned).trimmingCharacters(in: .whitespacesAndNewlines)
        let limited = String(trimmed.prefix(maximumLength)).trimmingCharacters(in: .whitespacesAndNewlines)
        return limited.isEmpty ? nil : limited
    }
}
