import Foundation

// What an answer's model-stop tag asks: to stop a 3D model being built, named by its title, or the only one going.
nonisolated struct ModelStopAsk: Equatable, Sendable {
    let title: String?
    let say: String?
}

// Takes the model-stop tag out of an answer's text as it streams, so it is never spoken or shown, and keeps what the
// first whole tag asked for. A tag never closed, or with words beside it, asks for nothing.
nonisolated struct ModelStopTagReader {
    private static let opening = "<model-stop"
    private static let closing = "</model-stop>"

    private(set) var tagCount = 0
    private(set) var hasUnfinishedTag = false
    private var first: ModelStopAsk?
    private var hasTextBesideTag = false
    private var buffer = ""

    // The tag asks for nothing when it does not stand alone in the answer; known once the text has ended.
    var ask: ModelStopAsk? {
        hasTextBesideTag || hasUnfinishedTag ? nil : first
    }

    mutating func add(_ piece: String) -> String {
        buffer += piece
        return drain(isFinal: false)
    }

    mutating func finish() -> String {
        defer { buffer = "" }
        return drain(isFinal: true)
    }

    private mutating func drain(isFinal: Bool) -> String {
        var passed = ""
        while let start = Self.tagStart(in: buffer) {
            passed += buffer[..<start]
            let tag = buffer[start...]
            guard let end = Self.tagEnd(in: tag) else {
                hasUnfinishedTag = hasUnfinishedTag || isFinal
                buffer = isFinal ? "" : String(tag)
                return note(passed)
            }
            read(tag[..<end])
            buffer = String(tag[end...])
        }
        let kept = Self.possibleTagStart(atEndOf: buffer)
        passed += buffer[..<kept]
        if isFinal, kept < buffer.endIndex {
            hasUnfinishedTag = true
        }
        buffer = isFinal ? "" : String(buffer[kept...])
        return note(passed)
    }

    private mutating func note(_ text: String) -> String {
        if text.contains(where: { !$0.isWhitespace }) {
            hasTextBesideTag = true
        }
        return text
    }

    private mutating func read(_ tag: Substring) {
        tagCount += 1
        guard first == nil, let openingEnd = Self.openingEnd(in: tag) else { return }
        let attributes = tag[..<openingEnd]
        first = ModelStopAsk(
            title: Self.value(of: attributes.firstMatch(of: /\btitle\s*=\s*"([^"]*)"/.ignoresCase())?.output.1),
            say: Self.value(of: attributes.firstMatch(of: /\bsay\s*=\s*"([^"]*)"/.ignoresCase())?.output.1)
        )
    }

    private static func value(of attribute: Substring?) -> String? {
        let value = attribute?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return value.isEmpty ? nil : value
    }

    // "<model-stop" followed by a space, a line break, ">" or "/".
    private static func tagStart(in text: String) -> String.Index? {
        var searched = text.startIndex
        while let found = text.range(of: opening, options: .caseInsensitive, range: searched..<text.endIndex) {
            if let next = text[found.upperBound...].first, next.isWhitespace || next == ">" || next == "/" {
                return found.lowerBound
            }
            searched = found.upperBound
        }
        return nil
    }

    // An opening that ends in "/>" is the whole tag; otherwise the tag runs to its closing.
    private static func tagEnd(in tag: Substring) -> Substring.Index? {
        guard let openingEnd = openingEnd(in: tag) else { return nil }
        if tag[tag.index(before: openingEnd)] == "/" {
            return tag.index(after: openingEnd)
        }
        return tag.range(of: closing, options: .caseInsensitive, range: openingEnd..<tag.endIndex)?.upperBound
    }

    // The opening ends at the first ">" outside quotes.
    private static func openingEnd(in tag: Substring) -> Substring.Index? {
        var isQuoted = false
        for index in tag.indices {
            if tag[index] == "\"" {
                isQuoted.toggle()
            } else if tag[index] == ">", !isQuoted {
                return index
            }
        }
        return nil
    }

    // While the answer streams, the end of the text may be the first letters of an opening still arriving.
    private static func possibleTagStart(atEndOf text: String) -> String.Index {
        guard let last = text.lastIndex(of: "<") else { return text.endIndex }
        return opening.hasPrefix(text[last...].lowercased()) ? last : text.endIndex
    }
}
