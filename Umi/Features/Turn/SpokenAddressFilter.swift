import Foundation

// Keeps web addresses out of the spoken words as they stream: a Markdown link becomes its words, and a bare address
// is left out. The prompt asks for neither; this holds when a brain writes one anyway.
nonisolated struct SpokenAddressFilter {
    private enum Link {
        case waiting
        case notLink
        case link(words: String, rest: String)
    }

    // Words in brackets longer than this are not waited on as a link's words.
    private static let longestLinkWords = 200
    private static let schemes = ["https://", "http://"]
    private static let closingPunctuation: Set<Character> = [".", ",", ";", ":", "!", "?", ")"]

    private var buffer = ""

    mutating func add(_ piece: String) -> String {
        buffer += piece
        return drain(isFinal: false)
    }

    mutating func finish() -> String {
        drain(isFinal: true)
    }

    private mutating func drain(isFinal: Bool) -> String {
        var passed = ""
        while let start = [buffer.firstIndex(of: "["), Self.addressStart(in: buffer)].compactMap({ $0 }).min() {
            passed += buffer[..<start]
            buffer = String(buffer[start...])
            if buffer.first == "[" {
                switch Self.link(at: buffer, isFinal: isFinal) {
                case .waiting:
                    return passed
                case .notLink:
                    passed.append(buffer.removeFirst())
                case let .link(words, rest):
                    buffer = words + rest
                }
            } else {
                guard let rest = Self.droppingAddress(buffer, isFinal: isFinal) else { return passed }
                buffer = rest
            }
        }
        let kept = isFinal ? buffer.endIndex : Self.possibleAddressStart(atEndOf: buffer)
        passed += buffer[..<kept]
        buffer = String(buffer[kept...])
        return passed
    }

    // A link is "[words](address)"; text that can no longer become one is plain text.
    private static func link(at text: String, isFinal: Bool) -> Link {
        let afterBracket = text.dropFirst()
        guard let close = afterBracket.firstIndex(where: { $0 == "]" || $0 == "[" || $0.isNewline }) else {
            return isFinal || text.count > longestLinkWords ? .notLink : .waiting
        }
        guard afterBracket[close] == "]" else { return .notLink }
        let words = String(afterBracket[..<close])
        let target = afterBracket[afterBracket.index(after: close)...]
        guard let opening = target.first else { return isFinal ? .notLink : .waiting }
        guard opening == "(" else { return .notLink }
        let address = target.dropFirst()
        let start = address.prefix(schemes[0].count).lowercased()
        guard schemes.contains(where: { start.hasPrefix($0) }) else {
            return !isFinal && schemes.contains(where: { $0.hasPrefix(start) }) ? .waiting : .notLink
        }
        guard let end = address.firstIndex(where: { $0 == ")" || $0.isWhitespace }) else {
            return isFinal ? .link(words: words, rest: "") : .waiting
        }
        let rest = address[end] == ")" ? address[address.index(after: end)...] : address[end...]
        return .link(words: words, rest: String(rest))
    }

    // A bare address runs to the next space; punctuation right after it belongs to the sentence.
    private static func droppingAddress(_ text: String, isFinal: Bool) -> String? {
        let end = text.firstIndex(where: \.isWhitespace)
        guard end != nil || isFinal else { return nil }
        let address = text[..<(end ?? text.endIndex)]
        let punctuation = String(address.reversed().prefix { closingPunctuation.contains($0) }.reversed())
        return punctuation + text[(end ?? text.endIndex)...]
    }

    private static func addressStart(in text: String) -> String.Index? {
        schemes.compactMap { text.range(of: $0, options: .caseInsensitive)?.lowerBound }.min()
    }

    // The end of the text may be the first letters of an address still arriving.
    private static func possibleAddressStart(atEndOf text: String) -> String.Index {
        let longest = min(text.count, schemes[0].count - 1)
        guard longest > 0 else { return text.endIndex }
        let length = (1...longest).reversed().first { length in
            schemes.contains { $0.hasPrefix(text.suffix(length).lowercased()) }
        }
        return length.map { text.index(text.endIndex, offsetBy: -$0) } ?? text.endIndex
    }
}
