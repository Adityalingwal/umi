import Foundation

// What a search found: every chat holding all the words, newest activity first, of which the first ones are shown.
nonisolated struct ChatSearchResults: Equatable, Sendable {
    let foundCount: Int
    let shown: [ChatSearchResult]
    // How long the store took to read them, once its turn came.
    let storeTime: Duration
}

// A found chat: its name, marked where the name matched, and its best matching line, when a message matched.
nonisolated struct ChatSearchResult: Identifiable, Equatable, Sendable {
    struct Line: Equatable, Sendable {
        let messageID: UUID
        let text: MarkedText
    }

    let chat: ChatSummary
    let name: MarkedText
    let line: Line?

    var id: UUID { chat.id }
}

// A text with the parts the search words matched.
nonisolated struct MarkedText: Equatable, Sendable {
    struct Part: Equatable, Sendable {
        let text: String
        let isMatch: Bool
    }

    // The index puts these around each match; neither is typed in a chat.
    static let matchStart = "\u{2}"
    static let matchEnd = "\u{3}"

    let parts: [Part]

    init(plain text: String) {
        parts = [Part(text: text, isMatch: false)]
    }

    // A line break becomes a space, so a line reads as one line.
    init(marked text: String) {
        var parts: [Part] = []
        var isMatch = false
        var current = ""
        for character in text {
            switch String(character) {
            case Self.matchStart, Self.matchEnd:
                if !current.isEmpty {
                    parts.append(Part(text: current, isMatch: isMatch))
                }
                current = ""
                isMatch = String(character) == Self.matchStart
            default:
                current.append(character.isNewline ? " " : character)
            }
        }
        if !current.isEmpty {
            parts.append(Part(text: current, isMatch: isMatch))
        }
        self.parts = parts
    }

    var plain: String {
        parts.map(\.text).joined()
    }
}
