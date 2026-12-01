import Foundation

// Takes the chat-name tag out of an answer's text as it streams, so the name is never spoken or shown, and keeps the
// name of the first tag. A tag in an answer that was not asked for a name is taken out the same way. Once an opening
// is seen, everything up to its closing, or to the end of the answer, is kept out of the answer.
nonisolated struct ChatNameTagReader {
    private static let opening = "<chat-name>"
    private static let closing = "</chat-name>"
    // A name is a few words; a longer one is a slip, and is taken out but not used.
    private static let longestName = 300

    private(set) var name: String?
    private(set) var tagCount = 0
    private(set) var hasUnfinishedTag = false
    private var buffer = ""
    // What stands in a tag's place: nothing in the answer, a line break in the document check.
    private var tagStandIn = ""

    // The answer as the brain wrote it, each whole chat-name tag a line break, so the halves of a tag around one never
    // join; nil when a tag was never closed.
    static func removingTags(from text: String) -> String? {
        var reader = ChatNameTagReader()
        reader.tagStandIn = "\n"
        let rest = reader.add(text) + reader.finish()
        return reader.hasUnfinishedTag ? nil : rest
    }

    mutating func add(_ piece: String) -> String {
        buffer += piece
        return drain(isFinal: false)
    }

    // A tag still open at the end, or the start of one, is the name cut short: never text.
    mutating func finish() -> String {
        defer { buffer = "" }
        return drain(isFinal: true)
    }

    private mutating func drain(isFinal: Bool) -> String {
        var passed = ""
        while let open = buffer.range(of: Self.opening, options: .caseInsensitive) {
            passed += buffer[..<open.lowerBound]
            let rest = buffer[open.upperBound...]
            guard let close = rest.range(of: Self.closing, options: .caseInsensitive) else {
                if isFinal {
                    hasUnfinishedTag = true
                }
                buffer = isFinal ? "" : String(buffer[open.lowerBound...])
                return passed
            }
            read(rest[..<close.lowerBound])
            passed += tagStandIn
            buffer = String(rest[close.upperBound...])
        }
        let kept = Self.possibleTagStart(atEndOf: buffer)
        passed += buffer[..<kept]
        if isFinal, kept < buffer.endIndex {
            hasUnfinishedTag = true
        }
        buffer = isFinal ? "" : String(buffer[kept...])
        return passed
    }

    private mutating func read(_ content: Substring) {
        tagCount += 1
        let text = content.trimmingCharacters(in: .whitespacesAndNewlines)
        guard name == nil, !text.isEmpty, text.count <= Self.longestName else { return }
        name = text
    }

    // While the answer streams, the end of the text may be the first letters of an opening still arriving.
    private static func possibleTagStart(atEndOf text: String) -> String.Index {
        guard let last = text.lastIndex(of: "<") else { return text.endIndex }
        return opening.hasPrefix(text[last...].lowercased()) ? last : text.endIndex
    }
}
