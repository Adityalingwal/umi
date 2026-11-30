import Foundation

// Takes the source tags out of an answer's text as it streams, so they are never spoken or shown, and keeps the web
// pages they name for the chips under the answer.
nonisolated struct SourceTagReader {
    static let mostSources = 5
    // Only the prompt's own form is a source tag, so an HTML <source src=…> or a <source> in words stays text.
    private static let opening = "<source url="
    private static let closing = "</source>"
    // A tag with a long address and name is a few hundred characters; one not closed by then was a slip.
    private static let longestTag = 1_000
    private static let entities = [
        ("&lt;", "<"), ("&gt;", ">"), ("&quot;", "\""), ("&#39;", "'"), ("&apos;", "'"), ("&amp;", "&")
    ]

    private(set) var sources: [AnswerSource] = []
    private(set) var tagCount = 0
    private(set) var droppedCount = 0
    private var buffer = ""

    mutating func add(_ piece: String) -> String {
        buffer += piece
        return drain(isFinal: false)
    }

    // A tag still open at the end loses its opening; a partial opening at the very end is left out.
    mutating func finish() -> String {
        defer { buffer = "" }
        return drain(isFinal: true)
    }

    private mutating func drain(isFinal: Bool) -> String {
        var passed = ""
        while let start = buffer.range(of: Self.opening, options: .caseInsensitive)?.lowerBound {
            passed += buffer[..<start]
            buffer = String(buffer[start...])
            if let end = buffer.range(of: Self.closing, options: .caseInsensitive)?.upperBound {
                read(buffer[..<end])
                buffer = String(buffer[end...])
            } else if isFinal || buffer.count > Self.longestTag {
                dropOpening(isFinal: isFinal)
            } else {
                return passed
            }
        }
        // At the end a lone "<" is only text; a longer start of an opening is left out.
        let kept = Self.possibleTagStart(atEndOf: buffer, shortest: isFinal ? 2 : 1)
        passed += buffer[..<kept]
        buffer = isFinal ? "" : String(buffer[kept...])
        return passed
    }

    // Only the opening of a tag that was never closed is taken out; the words after it are passed on.
    private mutating func dropOpening(isFinal: Bool) {
        droppedCount += 1
        if let openingEnd = buffer.firstIndex(of: ">") {
            buffer = String(buffer[buffer.index(after: openingEnd)...])
        } else {
            buffer = isFinal ? "" : String(buffer.dropFirst(Self.opening.count))
        }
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

    // The end of the text may be the first letters of a tag still arriving.
    private static func possibleTagStart(atEndOf text: String, shortest: Int) -> String.Index {
        guard let last = text.lastIndex(of: "<"), text[last...].count >= shortest else { return text.endIndex }
        return opening.hasPrefix(text[last...].lowercased()) ? last : text.endIndex
    }
}
