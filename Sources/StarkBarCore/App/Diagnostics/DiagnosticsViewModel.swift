import Foundation

struct DiagnosticsViewModel: Equatable, Sendable {
    enum Status: Int, Comparable, Sendable {
        case unknown
        case ok
        case attention
        case error

        static func < (lhs: Status, rhs: Status) -> Bool {
            lhs.rawValue < rhs.rawValue
        }

        var title: String {
            switch self {
            case .unknown:
                return Strings.Diagnostics.statusUnknown
            case .ok:
                return Strings.Diagnostics.statusOK
            case .attention:
                return Strings.Diagnostics.statusAttention
            case .error:
                return Strings.Diagnostics.statusError
            }
        }

        var isProblem: Bool {
            self == .attention || self == .error
        }
    }

    enum Issue: Int, CaseIterable, Sendable {
        case serverFailed
        case hardwareMissing
        case touchBarServerDown
        case globalUnavailable
        case publicAPIMissing
        case serverStopped
        case globalOffScreen
        case hooksOutdated
        case hooksMissing
        case controlStripDown
        case presentationMode
        case sipDisabled

        var headline: String {
            switch self {
            case .serverFailed:
                return Strings.Diagnostics.Headline.serverFailed
            case .hardwareMissing:
                return Strings.Diagnostics.Headline.hardwareMissing
            case .touchBarServerDown:
                return Strings.Diagnostics.Headline.touchBarServerDown
            case .globalUnavailable:
                return Strings.Diagnostics.Headline.globalUnavailable
            case .publicAPIMissing:
                return Strings.Diagnostics.Headline.publicAPIMissing
            case .serverStopped:
                return Strings.Diagnostics.Headline.serverStopped
            case .globalOffScreen:
                return Strings.Diagnostics.Headline.globalOffScreen
            case .hooksOutdated:
                return Strings.Diagnostics.Headline.hooksOutdated
            case .hooksMissing:
                return Strings.Diagnostics.Headline.hooksMissing
            case .controlStripDown:
                return Strings.Diagnostics.Headline.controlStripDown
            case .presentationMode:
                return Strings.Diagnostics.Headline.presentationMode
            case .sipDisabled:
                return Strings.Diagnostics.Headline.sipDisabled
            }
        }
    }

    struct Row: Equatable, Sendable, Identifiable {
        var id: String
        var label: String
        var value: String
        var status: Status?
        var badge: String?
        var cause: String?
        var action: String?
        var issue: Issue?

        var badgeText: String? {
            status.map { badge ?? $0.title }
        }
    }

    struct Card: Equatable, Sendable, Identifiable {
        enum ID: String, CaseIterable, Sendable {
            case touchBar
            case server
            case hooks
            case environment
            case stats
            case sessions
        }

        var id: ID
        var title: String
        var symbols: [String]
        var rows: [Row]

        var status: Status? {
            rows.compactMap(\.status).max { rank($0) < rank($1) }
        }

        private func rank(_ status: Status) -> Int {
            status == .unknown ? -1 : status.rawValue
        }
    }

    struct Banner: Equatable, Sendable {
        var status: Status
        var headline: String
        var detail: String
        var problemCount: Int
    }

    var banner: Banner
    var cards: [Card]

    init(input: DiagnosticsInput, memoryFormatter: (UInt64) -> String = DiagnosticsFormat.formatMemory) {
        let cards = [
            Self.touchBarCard(input),
            Self.serverCard(input),
            Self.hooksCard(input),
            Self.environmentCard(input, memoryFormatter: memoryFormatter),
            Self.statsCard(input),
            Self.sessionsCard(input)
        ]
        self.cards = cards
        banner = Self.banner(from: cards)
    }

    func card(_ id: Card.ID) -> Card? {
        cards.first { $0.id == id }
    }

    func row(_ id: String) -> Row? {
        cards.lazy.flatMap(\.rows).first { $0.id == id }
    }

    var problemRows: [Row] {
        cards.flatMap(\.rows).filter { $0.status?.isProblem == true }
    }

    private static func banner(from cards: [Card]) -> Banner {
        let problems = cards.flatMap(\.rows).filter { $0.status?.isProblem == true }
        let ranked = problems
            .compactMap { row in row.issue.map { (row: row, issue: $0) } }
            .sorted { lhs, rhs in
                let (left, right) = (lhs.row.status ?? .ok, rhs.row.status ?? .ok)
                return left == right ? lhs.issue.rawValue < rhs.issue.rawValue : left > right
            }
        guard let top = ranked.first, let status = top.row.status else {
            return Banner(
                status: .ok,
                headline: Strings.Diagnostics.allGood,
                detail: Strings.Diagnostics.allGoodDetail,
                problemCount: 0
            )
        }
        let distinctProblems = Set(problems.map { row in row.issue.map { "issue.\($0.rawValue)" } ?? row.id }).count
        let others = distinctProblems - 1
        let detail = [top.row.cause, others > 0 ? Strings.Diagnostics.moreIssues(others) : nil]
            .compactMap { $0 }
            .joined(separator: " ")
        return Banner(status: status, headline: top.issue.headline, detail: detail, problemCount: distinctProblems)
    }
}
