import Foundation

// Takes the source tags out of an answer's text as it streams, so they are never spoken or shown, and keeps the web
// pages they name for the chips under the answer.
nonisolated struct SourceTagReader {
    static let mostSources = 5
    private static let closing = "</source>"
    // A tag with a long address and name is a few hundred characters; one not closed by then was a slip.
    private static let longestTag = 1_000
    private static let entities = [
        ("&lt;", "<"), ("&gt;", ">"), ("&quot;", "\""), ("&#39;", "'"), ("&apos;", "'"), ("&amp;", "&")
    ]

    private enum TagEnd {
        case closed(String.Index)
        case neverClosed
        case waiting
    }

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
        while let opener = Self.opener(in: buffer[...]) {
            passed += buffer[..<opener.lowerBound]
            buffer = String(buffer[opener.lowerBound...])
            switch Self.tagEnd(in: buffer) {
            case .closed(let end):
                read(buffer[..<end])
                buffer = String(buffer[end...])
            case .waiting where !isFinal:
                return passed
            case .neverClosed, .waiting:
                dropOpening(isFinal: isFinal)
            }
        }
        let kept = isFinal ? Self.partialOpeningAtEnd(of: buffer) : Self.possibleTagStart(atEndOf: buffer)
        passed += buffer[..<kept]
        buffer = isFinal ? "" : String(buffer[kept...])
        return passed
    }

    // Only the prompt's own form opens a tag, so an HTML <source src=…> or a <source> in words stays text.
    private static func opener(in text: Substring) -> Range<String.Index>? {
        text.firstMatch(of: /<source\s+url\s*=/.ignoresCase())?.range
    }

    // The text starts with an opener. A "/>" ends the tag at once; otherwise its closing ends it, but only within the
    // bound and with no other opener before it.
    private static func tagEnd(in text: String) -> TagEnd {
        guard let openingEnd = text.firstIndex(of: ">") else {
            return text.count > longestTag ? .neverClosed : .waiting
        }
        if text[text.index(before: openingEnd)] == "/" {
            return .closed(text.index(after: openingEnd))
        }
        let rest = text[openingEnd...]
        let nextOpener = opener(in: rest)
        if let close = rest.range(of: closing, options: .caseInsensitive),
           text.distance(from: text.startIndex, to: close.upperBound) <= longestTag,
           nextOpener.map({ $0.lowerBound > close.lowerBound }) ?? true {
            return .closed(close.upperBound)
        }
        return nextOpener != nil || text.count > longestTag ? .neverClosed : .waiting
    }

    // Only the opening of a tag that was never closed is taken out; the words after it are scanned again.
    private mutating func dropOpening(isFinal: Bool) {
        droppedCount += 1
        let openerEnd = Self.opener(in: buffer[...])?.upperBound ?? buffer.endIndex
        let nextOpener = Self.opener(in: buffer[openerEnd...])?.lowerBound ?? buffer.endIndex
        if let openingEnd = buffer[..<nextOpener].firstIndex(of: ">") {
            buffer = String(buffer[buffer.index(after: openingEnd)...])
        } else {
            buffer = isFinal && nextOpener == buffer.endIndex ? "" : String(buffer[openerEnd...])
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

    // While the answer streams, the end of the text may be the first letters of an opener still arriving.
    private static func possibleTagStart(atEndOf text: String) -> String.Index {
        guard let last = text.lastIndex(of: "<") else { return text.endIndex }
        let tail = text[last...]
        return "<source".hasPrefix(tail.lowercased()) || isOpenerStart(tail) ? last : text.endIndex
    }

    // At the end only "<source", a space or more and what may follow of an opener is left out; "<so" is text.
    private static func partialOpeningAtEnd(of text: String) -> String.Index {
        guard let last = text.lastIndex(of: "<"), isOpenerStart(text[last...]) else { return text.endIndex }
        return last
    }

    private static func isOpenerStart(_ tail: Substring) -> Bool {
        tail.wholeMatch(of: /<source\s+(u(r(l\s*)?)?)?/.ignoresCase()) != nil
    }
}
