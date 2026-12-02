import Foundation

struct DrawingReader {
    private static let mostSteps = 12
    private static let longestLine = 8_000

    private enum Start {
        case newDrawing
        case edit
        case reopen
    }

    private var pending = ""
    private var isEnded = false
    private var start: Start?
    private var scanner = SVGScanner()
    private var steps = 0
    private var hasSay = false
    private var footer = ""

    // The text after the SVG's closing tag, once it has closed; what is read before it is never given back.
    @discardableResult
    mutating func add(_ piece: String) throws -> String {
        guard start == .newDrawing || start == .edit else {
            pending += piece
            return ""
        }
        return try scanner.add(piece)
    }

    mutating func end() throws {
        isEnded = true
        try scanner.end()
    }

    // What followed the SVG's end when the SVG came in with the first line, taken once.
    mutating func takeFooter() -> String {
        defer { footer = "" }
        return footer
    }

    var isBodyClosed: Bool {
        scanner.isClosed
    }

    mutating func nextLine() throws -> DrawingLine? {
        switch start {
        case nil:
            return try readFirstLine()
        case .newDrawing, .edit:
            return try readSVG()
        case .reopen:
            return try readSay()
        }
    }

    // After the first line comes one SVG drawing, or for a show-again one line with a sentence.
    private mutating func readFirstLine() throws -> DrawingLine? {
        var text = try takeLine()
        while text?.allSatisfy(\.isWhitespace) == true {
            text = try takeLine()
        }
        guard let text else { return nil }
        let line = try DrawingLine.decode(text.trimmingCharacters(in: .whitespaces))
        switch line {
        case .newDrawing:
            start = .newDrawing
        case .edit:
            start = .edit
        case .reopen:
            start = .reopen
        default:
            throw DrawingError.unreadableLine
        }
        if start != .reopen {
            footer = try scanner.add(pending)
            pending = ""
        }
        return line
    }

    private mutating func readSVG() throws -> DrawingLine? {
        while let part = scanner.nextPart() {
            switch part {
            case .definitions(let markup):
                return .definitions(markup)
            case .step(let step):
                steps += 1
                guard steps <= Self.mostSteps else { throw DrawingError.tooLarge }
                return .step(step)
            }
        }
        if isEnded, !scanner.isClosed {
            throw DrawingError.incomplete
        }
        if isEnded, steps == 0 {
            throw DrawingError.empty
        }
        return nil
    }

    private mutating func readSay() throws -> DrawingLine? {
        while let text = try takeLine() {
            let trimmed = text.trimmingCharacters(in: .whitespaces)
            guard !trimmed.isEmpty else { continue }
            guard !hasSay, case .say(let say) = try DrawingLine.decode(trimmed) else {
                throw DrawingError.unreadableLine
            }
            hasSay = true
            return .say(say)
        }
        if isEnded, !hasSay {
            throw DrawingError.empty
        }
        return nil
    }

    private mutating func takeLine() throws -> String? {
        if let newline = pending.firstIndex(where: \.isNewline) {
            let text = String(pending[..<newline])
            pending = String(pending[pending.index(after: newline)...])
            return text
        }
        guard pending.count <= Self.longestLine else { throw DrawingError.tooLarge }
        guard isEnded, !pending.isEmpty else { return nil }
        defer { pending = "" }
        return pending
    }
}
