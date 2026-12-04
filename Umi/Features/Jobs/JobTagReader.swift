import Foundation

// Takes the job tag out of an answer's text as it streams, so it is never spoken or shown.
nonisolated struct JobTagReader {
    enum Problem: Equatable {
        case unfinishedTag
        case missingNameOrTask
        case missingMessage
        case secondTag
        case notStandingAlone
    }

    private enum Kind: String, CaseIterable {
        case start = "job"
        case stop = "job-stop"
        case message = "job-message"

        var opening: String { "<" + rawValue }
        var closing: String { "</" + rawValue + ">" }
    }

    private(set) var ask: JobAsk?
    private(set) var problems: [Problem] = []
    private var buffer = ""
    private var openKind: Kind?
    private var hasTextBesideTag = false

    mutating func add(_ piece: String) -> String {
        buffer += piece
        var passed = ""
        while true {
            if let kind = openKind {
                guard let end = Self.tagEnd(of: kind, in: buffer, honoringQuotes: true) else { return passed }
                read(String(buffer[..<end]), as: kind, honoringQuotes: true)
                buffer = String(buffer[end...])
                openKind = nil
            } else if let (start, kind) = Self.tagStart(in: buffer) {
                note(buffer[..<start])
                passed += buffer[..<start]
                buffer = String(buffer[start...])
                openKind = kind
            } else {
                let kept = Self.possibleTagStart(atEndOf: buffer)
                note(buffer[..<kept])
                passed += buffer[..<kept]
                buffer = String(buffer[kept...])
                return passed
            }
        }
    }

    // A tag the answer never closed does nothing, and nor does one inside other words, such as a quote of one.
    mutating func finish() -> String {
        var passed = ""
        // A job opening with an odd quote in it ends at its first ">", as it did before quotes were honoured.
        if openKind == .start, let end = Self.tagEnd(of: .start, in: buffer, honoringQuotes: false) {
            read(String(buffer[..<end]), as: .start, honoringQuotes: false)
            buffer = String(buffer[end...])
            openKind = nil
            passed = add("")
        }
        let wasInsideTag = openKind != nil
        defer {
            buffer = ""
            openKind = nil
        }
        if wasInsideTag {
            problems.append(.unfinishedTag)
        } else {
            note(buffer[...])
        }
        if ask != nil, hasTextBesideTag {
            ask = nil
            problems.append(.notStandingAlone)
        }
        return passed + (wasInsideTag ? "" : buffer)
    }

    private mutating func note(_ text: Substring) {
        if text.contains(where: { !$0.isWhitespace }) {
            hasTextBesideTag = true
        }
    }

    private mutating func read(_ tag: String, as kind: Kind, honoringQuotes: Bool) {
        guard ask == nil else {
            problems.append(.secondTag)
            return
        }
        let openEnd = Self.openingEnd(in: tag, of: kind, honoringQuotes: honoringQuotes)
        let attributes = openEnd.map { tag[tag.startIndex..<$0] } ?? ""
        let say = Self.value(of: attributes.firstMatch(of: /\bsay\s*=\s*"([^"]*)"/.ignoresCase())?.output.1)
        let content = Self.content(of: tag, kind: kind, after: openEnd)
        switch kind {
        case .start:
            let name = Self.value(of: attributes.firstMatch(of: /\bname\s*=\s*"([^"]*)"/.ignoresCase())?.output.1)
            guard let name, !content.isEmpty else {
                problems.append(.missingNameOrTask)
                return
            }
            let fileNames = Self.fileNames(in: attributes)
            ask = .start(JobRequest(name: name, task: content, startLine: say, fileNames: fileNames))
        case .stop:
            ask = .stop(say: say)
        case .message:
            guard !content.isEmpty else {
                problems.append(.missingMessage)
                return
            }
            let job = Self.value(of: attributes.firstMatch(of: /\bjob\s*=\s*"([^"]*)"/.ignoresCase())?.output.1)
            ask = .message(content, job: job, say: say)
        }
    }

    // A job about several files names each in a "file" attribute of its own, kept as written: a file's name may
    // begin or end with a space.
    private static func fileNames(in attributes: Substring) -> [String] {
        attributes.matches(of: /\bfile\s*=\s*"([^"]*)"/.ignoresCase())
            .map { String($0.output.1) }
            .filter { !$0.isEmpty }
    }

    // In a job opening, a ">" inside an attribute's quotes, such as in a file's name, does not end it. A stop or
    // message opening ends at its first ">", so a quote of one in other words stays as it was read before.
    private static func openingEnd(in text: String, of kind: Kind, honoringQuotes: Bool) -> String.Index? {
        guard kind == .start, honoringQuotes else { return text.firstIndex(of: ">") }
        var isQuoted = false
        for index in text.indices {
            if text[index] == "\"" {
                isQuoted.toggle()
            } else if text[index] == ">", !isQuoted {
                return index
            }
        }
        return nil
    }

    private static func content(of tag: String, kind: Kind, after open: String.Index?) -> String {
        guard let open,
              let close = tag.range(of: kind.closing, options: [.caseInsensitive, .backwards]),
              open < close.lowerBound else { return "" }
        return tag[tag.index(after: open)..<close.lowerBound].trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func value(of attribute: Substring?) -> String? {
        let value = attribute?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return value.isEmpty ? nil : value
    }

    // An opening that ends in "/>" is the whole tag; otherwise the tag runs to its closing.
    private static func tagEnd(of kind: Kind, in text: String, honoringQuotes: Bool) -> String.Index? {
        guard let openEnd = openingEnd(in: text, of: kind, honoringQuotes: honoringQuotes) else { return nil }
        if openEnd > text.startIndex, text[text.index(before: openEnd)] == "/" {
            return text.index(after: openEnd)
        }
        return text.range(of: kind.closing, options: .caseInsensitive, range: openEnd..<text.endIndex)?.upperBound
    }

    // "<job" begins all three openings, so the letters after it decide which one it is.
    private static func tagStart(in text: String) -> (String.Index, Kind)? {
        var searched = text.startIndex
        let opening = Kind.start.opening
        while let found = text.range(of: opening, options: .caseInsensitive, range: searched..<text.endIndex) {
            let rest = text[found.upperBound...].lowercased()
            let kind = Kind.allCases.first { kind in
                let suffix = kind.rawValue.dropFirst(Kind.start.rawValue.count)
                guard rest.hasPrefix(suffix), let next = rest.dropFirst(suffix.count).first else { return false }
                return next.isWhitespace || next == ">" || next == "/"
            }
            if let kind {
                return (found.lowerBound, kind)
            }
            searched = found.upperBound
        }
        return nil
    }

    // The end of the text may be the first letters of a tag still arriving.
    private static func possibleTagStart(atEndOf text: String) -> String.Index {
        guard let last = text.lastIndex(of: "<") else { return text.endIndex }
        let rest = text[last...].lowercased()
        return Kind.allCases.contains { $0.opening.hasPrefix(rest) } ? last : text.endIndex
    }
}
