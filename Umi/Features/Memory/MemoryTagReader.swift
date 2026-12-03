import Foundation

// Takes the remember tags out of an answer's text as it streams, so they are never spoken or shown, and keeps what each
// whole tag asked for: <remember kind="rule">Note</remember> saves a note, and replaces="3" in the opening replaces the
// note with that id. Once an opening is seen, everything up to its closing, or to the end of the answer, is kept out of
// the answer; a tag never closed asks for nothing, and does not undo a whole tag before it.
nonisolated struct MemoryTagReader {
    private static let opening = "<remember"
    private static let closing = "</remember>"

    private(set) var changes: [MemoryChange] = []
    private(set) var tagCount = 0
    private(set) var droppedCount = 0
    private(set) var hasUnfinishedTag = false
    private var buffer = ""

    mutating func add(_ piece: String) -> String {
        buffer += piece
        return drain(isFinal: false)
    }

    // A tag still open at the end, or the start of one, is the request cut short: never text.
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
                if isFinal {
                    hasUnfinishedTag = true
                }
                buffer = isFinal ? "" : String(tag)
                return passed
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
        return passed
    }

    private mutating func read(_ tag: Substring) {
        tagCount += 1
        guard let openingEnd = Self.openingEnd(in: tag),
              let close = tag.range(of: Self.closing, options: [.caseInsensitive, .backwards]),
              openingEnd < close.lowerBound else {
            droppedCount += 1
            return
        }
        let attributes = tag[..<openingEnd]
        let text = tag[tag.index(after: openingEnd)..<close.lowerBound].trimmingCharacters(in: .whitespacesAndNewlines)
        let kind = attributes.firstMatch(of: /\bkind\s*=\s*"([^"]*)"/.ignoresCase())
            .flatMap { MemoryKind(rawValue: $0.output.1.trimmingCharacters(in: .whitespaces).lowercased()) } ?? .fact
        guard !text.isEmpty else {
            droppedCount += 1
            return
        }
        guard let replaces = attributes.firstMatch(of: /\breplaces\s*=\s*"([^"]*)"/.ignoresCase()) else {
            changes.append(.save(kind: kind, text: text))
            return
        }
        guard let id = Int(replaces.output.1.trimmingCharacters(in: .whitespaces)) else {
            droppedCount += 1
            return
        }
        changes.append(.replace(id: id, kind: kind, text: text))
    }

    // "<remember" followed by a space, a line break, ">" or "/".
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
