// Holds the API answer's first text until a piece of it would reach the user, so a fallback starts clean.
// Whitespace and an opening tag still being read reach no one; a word, a whole opening tag
// (a mark is drawn) or a drawing's first brace (the board opens) do.
nonisolated struct ClaudeAPIOpening {
    // As long as the longest opening tag the mark reader waits for.
    private static let longestTag = 400

    private var held = ""
    private(set) var hasReachedUser = false

    mutating func add(_ piece: String) -> String? {
        guard !hasReachedUser else { return piece }
        held += piece
        guard Self.reachesUser(held) else { return nil }
        hasReachedUser = true
        defer { held = "" }
        return held
    }

    mutating func rest() -> String? {
        defer { held = "" }
        return held.isEmpty ? nil : held
    }

    private static func reachesUser(_ text: String) -> Bool {
        let start = text.drop { $0.isWhitespace }
        switch start.first {
        case nil: return false
        case "<": return start.contains(">") || start.count > longestTag
        default: return true
        }
    }
}
