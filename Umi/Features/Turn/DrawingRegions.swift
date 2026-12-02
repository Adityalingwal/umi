import Foundation

// Tells, as a drawing answer streams in, which text is the SVG itself: from its "<svg" to its closing tag, which the
// drawing reader announces. A spoken answer has none.
nonisolated struct DrawingRegions {
    private static let svgOpening = "<svg"

    private enum Region {
        case head
        case body
        case foot
    }

    private var region = Region.head
    private var held = ""
    private var startsWithBrace: Bool?

    mutating func route(_ piece: String) -> (outside: String, body: String) {
        switch region {
        case .head:
            return routeHead(held + piece)
        case .body:
            return ("", piece)
        case .foot:
            return (piece, "")
        }
    }

    mutating func bodyEnded() {
        region = .foot
    }

    // Text still held back at the end of the answer is not the start of an SVG.
    mutating func finish() -> String {
        defer { held = "" }
        return held
    }

    private mutating func routeHead(_ text: String) -> (outside: String, body: String) {
        held = ""
        if startsWithBrace == nil {
            startsWithBrace = text.first { !$0.isWhitespace }.map { $0 == "{" }
        }
        guard startsWithBrace == true else { return (text, "") }
        guard let opening = text.range(of: Self.svgOpening) else {
            held = Self.partialOpening(at: text)
            return (String(text.dropLast(held.count)), "")
        }
        region = .body
        return (String(text[..<opening.lowerBound]), String(text[opening.lowerBound...]))
    }

    // The end of the text may be the first letters of the SVG still arriving.
    private static func partialOpening(at text: String) -> String {
        for length in stride(from: min(svgOpening.count - 1, text.count), through: 1, by: -1) {
            let suffix = String(text.suffix(length))
            if svgOpening.hasPrefix(suffix) {
                return suffix
            }
        }
        return ""
    }
}
