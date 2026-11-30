import Foundation

// Takes the document-needed tag out of an answer's text as it streams, so it is never spoken or shown. The answer asks
// for the front window's document only when its whole raw text, whitespace aside, is one tag; any other tag is only
// taken out.
nonisolated struct DocumentTagReader {
    private static let forms = ["<document-needed></document-needed>", "<document-needed/>"]

    private(set) var tagCount = 0
    private var buffer = ""

    // Checked on the answer as the brain wrote it, before any other tag was taken out.
    static func isWholeAnswer(_ raw: String) -> Bool {
        forms.contains(raw.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    mutating func add(_ piece: String) -> String {
        buffer += piece
        for form in Self.forms {
            tagCount += buffer.components(separatedBy: form).count - 1
            buffer = buffer.replacing(form, with: "")
        }
        let kept = Self.possibleTagStart(atEndOf: buffer)
        defer { buffer = String(buffer[kept...]) }
        return String(buffer[..<kept])
    }

    mutating func finish() -> String {
        defer { buffer = "" }
        return buffer
    }

    // While the answer streams, the end of the text may be the first letters of a tag still arriving.
    private static func possibleTagStart(atEndOf text: String) -> String.Index {
        text.indices.first { index in
            text[index] == "<" && forms.contains { $0.hasPrefix(text[index...]) }
        } ?? text.endIndex
    }
}
