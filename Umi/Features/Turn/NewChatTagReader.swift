import Foundation

// Takes the new-chat tag out of an answer's text as it streams, so it is never spoken or shown, and keeps what the
// first tag asked for: an empty new chat, or one that starts from the tag's note with the files it names. Once an
// opening is seen, everything up to its closing, or to the end of the answer, is kept out of the answer; a tag never
// closed asks for nothing.
nonisolated struct NewChatTagReader {
    private static let opening = "<new-chat"
    private static let closing = "</new-chat>"

    private(set) var tagCount = 0
    private(set) var hasUnfinishedTag = false
    private(set) var isNoteTooLong = false
    private var firstRequest: NewChatRequest?
    private var buffer = ""

    var request: NewChatRequest? {
        hasUnfinishedTag ? nil : firstRequest
    }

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
        guard firstRequest == nil, let openingEnd = Self.openingEnd(in: tag) else { return }
        let attributes = tag[..<openingEnd]
        let fileNames = attributes.matches(of: /\bfile\s*=\s*"([^"]*)"/.ignoresCase())
            .map { String($0.output.1) }
            .filter { !$0.isEmpty }
        let content = tag[tag.index(after: openingEnd)...]
        let note = content.range(of: Self.closing, options: [.caseInsensitive, .backwards])
            .map { String(content[..<$0.lowerBound]) }
        let length = note?.trimmingCharacters(in: .whitespacesAndNewlines).count ?? 0
        isNoteTooLong = length > NewChatRequest.longestNote
        firstRequest = NewChatRequest(note: note, fileNames: fileNames)
    }

    // "<new-chat" followed by a space, a line break, ">" or "/".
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

    // A file's name may hold ">", so the opening ends at the first ">" outside quotes.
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
