import Foundation

// Takes the source tags out of an answer's text as it streams, so they are never spoken or shown, and keeps the web
// pages they name for the chips under the answer.
nonisolated struct SourceTagReader {
    static let mostSources = 5
    private static let opening = "<source"
    private static let closing = "</source>"
    private static let entities = [
        ("&lt;", "<"), ("&gt;", ">"), ("&quot;", "\""), ("&#39;", "'"), ("&apos;", "'"), ("&amp;", "&")
    ]

    private(set) var sources: [AnswerSource] = []
    private(set) var tagCount = 0
    private var buffer = ""

    mutating func add(_ piece: String) -> String {
        buffer += piece
        var passed = ""
        while let start = Self.tagStart(in: buffer) {
            passed += buffer[..<start]
            buffer = String(buffer[start...])
            guard let end = Self.tagEnd(in: buffer) else { return passed }
            read(buffer[..<end])
            buffer = String(buffer[end...])
        }
        let kept = Self.possibleTagStart(atEndOf: buffer)
        passed += buffer[..<kept]
        buffer = String(buffer[kept...])
        return passed
    }

    // A tag the answer never closed is left out: its page may not be whole.
    mutating func finish() -> String {
        defer { buffer = "" }
        guard let start = Self.tagStart(in: buffer) else { return buffer }
        return String(buffer[..<start])
    }

    private mutating func read(_ tag: Substring) {
        tagCount += 1
        guard let openingEnd = tag.firstIndex(of: ">") else { return }
        let attributes = tag[..<openingEnd]
        let address = attributes.firstMatch(of: /\burl\s*=\s*(?:"([^"]*)"|'([^']*)')/.ignoresCase())
            .flatMap { $0.output.1 ?? $0.output.2 }
        let nameEnd = tag.range(of: Self.closing, options: [.caseInsensitive, .backwards])?.lowerBound ?? tag.endIndex
        let name = openingEnd < nameEnd ? tag[tag.index(after: openingEnd)..<nameEnd] : ""
        guard sources.count < Self.mostSources,
              let address,
              let source = AnswerSource(address: Self.unescaped(address), siteName: Self.unescaped(name)),
              !sources.contains(where: { $0.address == source.address }) else { return }
        sources.append(source)
    }

    // Brains write the tag as markup, so an address may come with "&" written as "&amp;".
    private static func unescaped(_ text: Substring) -> String {
        entities.reduce(String(text)) { text, entity in text.replacing(entity.0, with: entity.1) }
    }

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
    private static func tagEnd(in text: String) -> String.Index? {
        guard let openingEnd = text.firstIndex(of: ">") else { return nil }
        if openingEnd > text.startIndex, text[text.index(before: openingEnd)] == "/" {
            return text.index(after: openingEnd)
        }
        return text.range(of: closing, options: .caseInsensitive, range: openingEnd..<text.endIndex)?.upperBound
    }

    // The end of the text may be the first letters of a tag still arriving.
    private static func possibleTagStart(atEndOf text: String) -> String.Index {
        guard let last = text.lastIndex(of: "<") else { return text.endIndex }
        return opening.hasPrefix(text[last...].lowercased()) ? last : text.endIndex
    }
}
