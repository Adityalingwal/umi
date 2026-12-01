import Foundation

// Takes the next-step tags out of an answer's text as it streams, so a suggestion is never spoken or shown in the
// answer, and keeps the questions of the first three whole tags. A tag in an answer that was not asked for suggestions
// is taken out the same way. Once an opening is seen, everything up to its closing, or to the end of the answer, is
// kept out of the answer.
nonisolated struct NextStepTagReader {
    static let mostSteps = 3
    private static let opening = "<next-step>"
    private static let closing = "</next-step>"
    // A question the user may ask next is short; a longer one is a slip, and is taken out but not used.
    private static let longestStep = 120

    private(set) var steps: [String] = []
    private(set) var tagCount = 0
    private(set) var hasUnfinishedTag = false
    private var buffer = ""
    // What stands in a tag's place: nothing in the answer, a line break in the document check.
    private var tagStandIn = ""

    // The answer as the brain wrote it, each whole next-step tag a line break; nil when a tag was never closed.
    static func removingTags(from text: String) -> String? {
        var reader = NextStepTagReader()
        reader.tagStandIn = "\n"
        let rest = reader.add(text) + reader.finish()
        return reader.hasUnfinishedTag ? nil : rest
    }

    mutating func add(_ piece: String) -> String {
        buffer += piece
        return drain(isFinal: false)
    }

    // A tag still open at the end, or the start of one, is the question cut short: never text.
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
        guard steps.count < Self.mostSteps, !text.isEmpty, text.count <= Self.longestStep,
              !steps.contains(text) else { return }
        steps.append(text)
    }

    // While the answer streams, the end of the text may be the first letters of an opening still arriving.
    private static func possibleTagStart(atEndOf text: String) -> String.Index {
        guard let last = text.lastIndex(of: "<") else { return text.endIndex }
        return opening.hasPrefix(text[last...].lowercased()) ? last : text.endIndex
    }
}
