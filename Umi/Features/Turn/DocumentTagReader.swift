import Foundation

// Takes the document-needed tag out of an answer's text as it streams, so it is never spoken or shown. The answer asks
// for the front window's document only when the tag is all it holds; a tag beside words is only taken out.
nonisolated struct DocumentTagReader {
    private static let forms = ["<document-needed></document-needed>", "<document-needed/>"]

    private(set) var tagCount = 0
    private(set) var hasPassedWords = false
    private var buffer = ""

    var isWholeAnswer: Bool {
        tagCount > 0 && !hasPassedWords
    }

    mutating func add(_ piece: String) -> String {
        buffer += piece
        for form in Self.forms {
            tagCount += buffer.components(separatedBy: form).count - 1
            buffer = buffer.replacing(form, with: "")
        }
        let kept = Self.possibleTagStart(atEndOf: buffer)
        return pass(String(buffer[..<kept]), keeping: String(buffer[kept...]))
    }

    mutating func finish() -> String {
        pass(buffer, keeping: "")
    }

    private mutating func pass(_ text: String, keeping rest: String) -> String {
        buffer = rest
        if text.contains(where: { !$0.isWhitespace }) {
            hasPassedWords = true
        }
        return text
    }

    // While the answer streams, the end of the text may be the first letters of a tag still arriving.
    private static func possibleTagStart(atEndOf text: String) -> String.Index {
        text.indices.first { index in
            text[index] == "<" && forms.contains { $0.hasPrefix(text[index...]) }
        } ?? text.endIndex
    }
}
