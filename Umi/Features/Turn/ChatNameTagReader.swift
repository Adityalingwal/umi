import Foundation

// Takes the chat-name tag out of an answer's text as it streams, so the name is never spoken or shown, and keeps the
// name of the first tag. A tag in an answer that was not asked for a name is taken out the same way.
nonisolated struct ChatNameTagReader {
    private static let opening = "<chat-name>"
    private static let closing = "</chat-name>"
    // A name is a few words; an opening not closed by then was a slip, so only the opening is taken out.
    private static let longestName = 300

    private(set) var name: String?
    private(set) var tagCount = 0
    private var buffer = ""

    // The answer as the brain wrote it, less its chat-name tags.
    static func removingTags(from text: String) -> String {
        var reader = ChatNameTagReader()
        return reader.add(text) + reader.finish()
    }

    mutating func add(_ piece: String) -> String {
        buffer += piece
        return drain(isFinal: false)
    }

    // The name comes last, so a tag still open at the end, or the start of one, is the name cut short: never text.
    mutating func finish() -> String {
        defer { buffer = "" }
        return drain(isFinal: true)
    }

    private mutating func drain(isFinal: Bool) -> String {
        var passed = ""
        while let open = buffer.range(of: Self.opening, options: .caseInsensitive) {
            passed += buffer[..<open.lowerBound]
            let rest = buffer[open.upperBound...]
            if let close = rest.range(of: Self.closing, options: .caseInsensitive) {
                read(rest[..<close.lowerBound])
                buffer = String(rest[close.upperBound...])
            } else if rest.count > Self.longestName {
                buffer = String(rest)
            } else {
                buffer = isFinal ? "" : String(buffer[open.lowerBound...])
                return passed
            }
        }
        let kept = Self.possibleTagStart(atEndOf: buffer)
        passed += buffer[..<kept]
        buffer = isFinal ? "" : String(buffer[kept...])
        return passed
    }

    private mutating func read(_ content: Substring) {
        tagCount += 1
        let text = content.trimmingCharacters(in: .whitespacesAndNewlines)
        guard name == nil, !text.isEmpty else { return }
        name = text
    }

    // While the answer streams, the end of the text may be the first letters of an opening still arriving.
    private static func possibleTagStart(atEndOf text: String) -> String.Index {
        guard let last = text.lastIndex(of: "<") else { return text.endIndex }
        return opening.hasPrefix(text[last...].lowercased()) ? last : text.endIndex
    }
}
