import Foundation

nonisolated struct ClaudeAPIOpening {
    // As long as the longest opening tag the mark reader waits for.
    private static let longestTag = 400
    // As long as the longest source tag the answer reader waits for.
    private static let longestSourceTag = 1_000
    private static let jobTags = ["job", "job-stop", "job-message"]
    private static let markTags = ["point", "box", "stroke", "arrow", "shape"]

    private var held = ""
    private(set) var hasReachedUser = false

    mutating func add(_ piece: String) -> String? {
        guard !hasReachedUser else { return piece }
        held += piece
        guard Self.reachesUser(held[...]) else { return nil }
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
    // A source, chat-name, next-step, new-chat, remember, forget or offer tag is never shown, so the text after it
    // decides.
    private static func reachesUser(_ text: Substring) -> Bool {
        let start = text.drop { $0.isWhitespace }
        for tag in [
            sourceTag(at: start), nameTag(at: start), nextStepTag(at: start), newChatTag(at: start),
            memoryTag(at: start, name: "remember"), memoryTag(at: start, name: "forget"),
            memoryTag(at: start, name: "offer")
        ] {
            switch tag {
            case .unfinished: return false
            case .whole(let rest): return reachesUser(rest)
            case .notOne: continue
            }
        }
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

    private enum UnshownTag {
        case notOne
        case unfinished
        case whole(rest: Substring)
    }

    // The answer reader's own form: "<source", a space, "url=", ended by "/>" or its closing within the bound.
    private static func sourceTag(at text: Substring) -> UnshownTag {
        guard text.prefixMatch(of: /<source\s+url\s*=/.ignoresCase()) != nil else { return .notOne }
        let isWithinBound = text.count <= longestSourceTag
        guard let openingEnd = tagEnd(in: text) else { return isWithinBound ? .unfinished : .notOne }
        let afterOpening = text[text.index(after: openingEnd)...]
        if text[text.index(before: openingEnd)] == "/" {
            return .whole(rest: afterOpening)
        }
        guard let closing = afterOpening.range(of: "</source>", options: .caseInsensitive),
              text.distance(from: text.startIndex, to: closing.upperBound) <= longestSourceTag else {
            return isWithinBound ? .unfinished : .notOne
        }
        return .whole(rest: afterOpening[closing.upperBound...])
    }

    // The answer reader's own form: "<chat-name>" and everything up to its closing, however long, is never shown.
    private static func nameTag(at text: Substring) -> UnshownTag {
        guard text.lowercased().hasPrefix("<chat-name>") else { return .notOne }
        guard let closing = text.range(of: "</chat-name>", options: .caseInsensitive) else { return .unfinished }
        return .whole(rest: text[closing.upperBound...])
    }

    // The answer reader's own form: "<next-step>" and everything up to its closing, however long, is never shown.
    private static func nextStepTag(at text: Substring) -> UnshownTag {
        guard text.lowercased().hasPrefix("<next-step>") else { return .notOne }
        guard let closing = text.range(of: "</next-step>", options: .caseInsensitive) else { return .unfinished }
        return .whole(rest: text[closing.upperBound...])
    }

    // The answer reader's own form: "<new-chat", then a space, ">" or "/", and everything up to "/>" or its closing,
    // however long, is never shown.
    private static func newChatTag(at text: Substring) -> UnshownTag {
        guard text.prefixMatch(of: /<new-chat[\s>\/]/.ignoresCase()) != nil else { return .notOne }
        guard let openingEnd = tagEnd(in: text) else { return .unfinished }
        let afterOpening = text[text.index(after: openingEnd)...]
        if text[text.index(before: openingEnd)] == "/" {
            return .whole(rest: afterOpening)
        }
        guard let closing = afterOpening.range(of: "</new-chat>", options: .caseInsensitive) else { return .unfinished }
        return .whole(rest: afterOpening[closing.upperBound...])
    }

    // The answer reader's own form: "<remember", "<forget" or "<offer", then a space, ">" or "/", and everything up to
    // "/>" or its closing, however long, is never shown.
    private static func memoryTag(at text: Substring, name: String) -> UnshownTag {
        let opening = "<" + name
        guard text.prefix(opening.count).lowercased() == opening,
              let next = text.dropFirst(opening.count).first,
              next.isWhitespace || next == ">" || next == "/" else { return .notOne }
        guard let openingEnd = tagEnd(in: text) else { return .unfinished }
        let afterOpening = text[text.index(after: openingEnd)...]
        if text[text.index(before: openingEnd)] == "/" {
            return .whole(rest: afterOpening)
        }
        guard let closing = afterOpening.range(of: "</\(name)>", options: .caseInsensitive) else { return .unfinished }
        return .whole(rest: afterOpening[closing.upperBound...])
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
