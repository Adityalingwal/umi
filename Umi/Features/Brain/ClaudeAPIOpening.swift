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

    // Held text never reaches the reader, so a fallback replays the question into a clean parser.
    // A mark is drawn at the first letter of its name and a job tag acts only once the answer ends;
    // a drawing's first brace opens the board at once.
    private static func reachesUser(_ text: String) -> Bool {
        let start = text.drop { $0.isWhitespace }
        switch start.first {
        case nil:
            return false
        case "<" where start.hasPrefix("<job"):
            return false
        case "<":
            guard let tagEnd = start.firstIndex(of: ">") else { return start.count > longestTag }
            return start[start.index(after: tagEnd)...].contains { !$0.isWhitespace }
        default:
            return true
        }
    }
}
