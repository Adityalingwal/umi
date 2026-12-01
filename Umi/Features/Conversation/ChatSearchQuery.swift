import Foundation

// What the user typed in the search box, as the words the index looks for. Words are split where the index's
// tokenizer splits them (at anything but a letter, a number, a mark or a private-use character), so each word is one
// term; the last one is a prefix while it is still being typed. Each word is quoted, so nothing typed is read as the
// index's own query syntax.
nonisolated struct ChatSearchQuery: Equatable, Sendable {
    let words: [String]
    let isLastWordPrefix: Bool

    // Nil when the text holds no word, such as only spaces or punctuation.
    init?(_ text: String) {
        var words: [String] = []
        var word = ""
        for scalar in text.unicodeScalars {
            if Self.isWordPart(scalar) {
                word.unicodeScalars.append(scalar)
            } else if !word.isEmpty {
                words.append(word)
                word = ""
            }
        }
        isLastWordPrefix = !word.isEmpty
        if !word.isEmpty {
            words.append(word)
        }
        guard !words.isEmpty else { return nil }
        self.words = words
    }

    // One match per word: a chat is found when each of them matches its name or one of its messages.
    var wordMatches: [String] {
        words.indices.map(match(ofWordAt:))
    }

    // A chat's line is the entry that matches the most words best.
    var anyWordMatch: String {
        wordMatches.joined(separator: " OR ")
    }

    private func match(ofWordAt index: Int) -> String {
        let quoted = "\"\(words[index])\""
        return index == words.count - 1 && isLastWordPrefix ? quoted + "*" : quoted
    }

    private static func isWordPart(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.properties.generalCategory {
        case .uppercaseLetter, .lowercaseLetter, .titlecaseLetter, .modifierLetter, .otherLetter,
             .decimalNumber, .letterNumber, .otherNumber, .privateUse,
             .nonspacingMark, .spacingMark, .enclosingMark:
            true
        default:
            false
        }
    }
}
