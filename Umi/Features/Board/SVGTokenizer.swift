import Foundation

nonisolated struct SVGTokenizer {
    private static let open = UInt8(ascii: "<")
    private static let close = UInt8(ascii: ">")
    private static let slash = UInt8(ascii: "/")
    private static let comment = Array("<!--".utf8)
    private static let commentEnd = Array("-->".utf8)
    private static let cdata = Array("<![CDATA[".utf8)
    private static let cdataEnd = Array("]]>".utf8)

    private var bytes: [UInt8] = []
    private var position = 0
    private var isEnded = false

    var byteCount: Int {
        bytes.count
    }

    // What came after the last token read, taken out for good.
    mutating func takeRemainder() -> String {
        defer { position = bytes.count }
        return string(position..<bytes.count)
    }

    mutating func add(_ text: String) {
        bytes += Array(text.utf8)
    }

    mutating func end() {
        isEnded = true
    }

    // Nil while the next token is not complete yet; what is left unfinished when the text ends is never a token.
    mutating func next() -> SVGToken? {
        guard position < bytes.count else { return nil }
        guard bytes[position] == Self.open else { return textToken() }
        guard position + 1 < bytes.count else { return nil }
        let second = bytes[position + 1]
        if startsWith(Self.comment) {
            return skip(past: Self.commentEnd, from: position + Self.comment.count)
        }
        if startsWith(Self.cdata) {
            return cdataToken()
        }
        if second == UInt8(ascii: "!") || second == UInt8(ascii: "?") {
            return skip(past: [Self.close], from: position + 2)
        }
        if second == Self.slash {
            return endToken()
        }
        guard Self.isNameStart(second) else {
            position += 1
            return .text("<")
        }
        return startToken()
    }

    private mutating func textToken() -> SVGToken? {
        let stop = bytes[position...].firstIndex(of: Self.open) ?? (isEnded ? bytes.count : nil)
        guard let stop else { return nil }
        defer { position = stop }
        return .text(string(position..<stop))
    }

    private mutating func skip(past ending: [UInt8], from start: Int) -> SVGToken? {
        guard let found = find(ending, from: start) else { return nil }
        position = found + ending.count
        return .ignored
    }

    private mutating func cdataToken() -> SVGToken? {
        let start = position + Self.cdata.count
        guard let found = find(Self.cdataEnd, from: start) else { return nil }
        defer { position = found + Self.cdataEnd.count }
        return .text(string(start..<found))
    }

    private mutating func endToken() -> SVGToken? {
        guard let stop = bytes[position...].firstIndex(of: Self.close) else { return nil }
        defer { position = stop + 1 }
        let name = string((position + 2)..<stop)
        return .end(name.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    private mutating func startToken() -> SVGToken? {
        guard let stop = endOfStartTag() else { return nil }
        defer { position = stop + 1 }
        let inner = string((position + 1)..<stop)
        return .start(SVGTagReader.read(inner))
    }

    // A ">" inside a quoted value does not end the tag.
    private func endOfStartTag() -> Int? {
        var quote: UInt8?
        for index in (position + 1)..<bytes.count {
            let byte = bytes[index]
            if let open = quote {
                quote = byte == open ? nil : open
            } else if byte == UInt8(ascii: "\"") || byte == UInt8(ascii: "'") {
                quote = byte
            } else if byte == Self.close {
                return index
            }
        }
        return nil
    }

    private func string(_ range: Range<Int>) -> String {
        String(bytes: bytes[range], encoding: .utf8) ?? ""
    }

    private func startsWith(_ pattern: [UInt8]) -> Bool {
        position + pattern.count <= bytes.count && bytes[position..<(position + pattern.count)].elementsEqual(pattern)
    }

    private func find(_ pattern: [UInt8], from start: Int) -> Int? {
        guard let first = pattern.first, start < bytes.count else { return nil }
        var index = start
        while let found = bytes[index...].firstIndex(of: first) {
            if found + pattern.count <= bytes.count, bytes[found..<(found + pattern.count)].elementsEqual(pattern) {
                return found
            }
            index = found + 1
        }
        return nil
    }

    private static func isNameStart(_ byte: UInt8) -> Bool {
        (UInt8(ascii: "a")...UInt8(ascii: "z")).contains(byte) || (UInt8(ascii: "A")...UInt8(ascii: "Z")).contains(byte)
    }
}
