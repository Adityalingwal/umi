import Foundation

// Takes the memory's tags out of an answer's text as it streams, so they are never spoken or shown, and keeps what each
// whole tag asked for: <remember kind="rule">Note</remember> saves a note, and replaces="3" in the opening replaces the
// note with that id; <forget id="3"/> removes the note with that id. Once an opening is seen, everything up to its
// closing, or to the end of the answer, is kept out of the answer; a tag never closed asks for nothing, and does not
// undo a whole tag before it.
nonisolated struct MemoryTagReader {
    private static let names = ["remember", "forget"]

    private(set) var changes: [MemoryChange] = []
    private(set) var tagCount = 0
    private(set) var forgetCount = 0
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
        if Self.name(of: tag) == "forget" {
            forgetCount += 1
            readForget(tag)
        } else {
            readRemember(tag)
        }
    }

    // The id is all a removal carries, never a note's words; anything between an opening and its closing is ignored.
    private mutating func readForget(_ tag: Substring) {
        guard let openingEnd = Self.openingEnd(in: tag),
              let id = tag[..<openingEnd].firstMatch(of: /\sid\s*=\s*"([^"]*)"/.ignoresCase())
                  .flatMap({ Int($0.output.1.trimmingCharacters(in: .whitespaces)) }) else {
            droppedCount += 1
            return
        }
        changes.append(.forget(id: id))
    }

    private mutating func readRemember(_ tag: Substring) {
        guard let openingEnd = Self.openingEnd(in: tag),
              let close = tag.range(of: "</remember>", options: [.caseInsensitive, .backwards]),
              openingEnd < close.lowerBound else {
            droppedCount += 1
            return
        }
        let attributes = tag[..<openingEnd]
        let text = tag[tag.index(after: openingEnd)..<close.lowerBound].trimmingCharacters(in: .whitespacesAndNewlines)
        let kind = attributes.firstMatch(of: /\skind\s*=\s*"([^"]*)"/.ignoresCase())
            .flatMap { MemoryKind(rawValue: $0.output.1.trimmingCharacters(in: .whitespaces).lowercased()) } ?? .fact
        guard !text.isEmpty else {
            droppedCount += 1
            return
        }
        guard let replaces = attributes.firstMatch(of: /\sreplaces\s*=\s*"([^"]*)"/.ignoresCase()) else {
            changes.append(.save(kind: kind, text: text))
            return
        }
        guard let id = Int(replaces.output.1.trimmingCharacters(in: .whitespaces)) else {
            droppedCount += 1
            return
        }
        changes.append(.replace(id: id, kind: kind, text: text))
    }

    // The first "<remember" or "<forget" followed by a space, a line break, ">" or "/".
    private static func tagStart(in text: String) -> String.Index? {
        names.compactMap { name in
            var searched = text.startIndex
            while let found = text.range(of: "<" + name, options: .caseInsensitive, range: searched..<text.endIndex) {
                if let next = text[found.upperBound...].first, next.isWhitespace || next == ">" || next == "/" {
                    return found.lowerBound
                }
                searched = found.upperBound
            }
            return nil
        }.min()
    }

    // The name of the tag that starts the text, in lower case.
    private static func name(of tag: Substring) -> String? {
        names.first { tag.lowercased().hasPrefix("<" + $0) }
    }

    // An opening that ends in "/>" is the whole tag; otherwise the tag runs to its closing.
    private static func tagEnd(in tag: Substring) -> Substring.Index? {
        guard let openingEnd = openingEnd(in: tag) else { return nil }
        if tag[tag.index(before: openingEnd)] == "/" {
            return tag.index(after: openingEnd)
        }
        guard let name = name(of: tag) else { return nil }
        return tag.range(of: "</\(name)>", options: .caseInsensitive, range: openingEnd..<tag.endIndex)?.upperBound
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
        let start = text[last...].lowercased()
        return names.contains { ("<" + $0).hasPrefix(start) } ? last : text.endIndex
    }
}
