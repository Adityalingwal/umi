nonisolated struct ClaudeAPIOpening {
    // As long as the longest opening tag the mark reader waits for.
    private static let longestTag = 400
    private static let jobTags = ["job", "job-stop", "job-message"]
    private static let markTags = ["point", "box", "stroke", "arrow", "shape"]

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
        guard let first = start.first else { return false }
        guard first == "<" else { return true }
        let name = start.dropFirst().prefix { $0.isLetter || $0 == "-" }.lowercased()
        let rest = start.dropFirst(name.count + 1)
        guard let next = rest.first else {
            return !(jobTags + markTags).contains { $0.hasPrefix(name) } && start.count > longestTag
        }
        let endsName = next.isWhitespace || next == "/" || next == ">"
        if endsName, jobTags.contains(name) {
            return false
        }
        guard endsName, markTags.contains(name) else {
            return start.contains(">") || start.count > longestTag
        }
        guard let end = tagEnd(in: start) else { return start.count > longestTag }
        return start[start.index(after: end)...].contains { !$0.isWhitespace }
    }

    // A label may hold ">", so the tag ends at the first ">" outside quotes.
    private static func tagEnd(in text: Substring) -> Substring.Index? {
        var quote: Character?
        for index in text.indices {
            let character = text[index]
            if let open = quote {
                if character == open {
                    quote = nil
                }
            } else if character == "\"" || character == "'" {
                quote = character
            } else if character == ">" {
                return index
            }
        }
        return nil
    }
}
