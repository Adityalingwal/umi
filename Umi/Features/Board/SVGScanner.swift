import Foundation

// Reads a drawing's SVG as it streams in and hands on, one by one, the step groups and the definitions they use,
// rewritten so that only what SVGAllowList names is left.
nonisolated struct SVGScanner {
    // What a brain's drawing may hold; a kept file may hold what cleaning made of it, see `SavedDrawing`.
    static let mostCharacters = 200_000
    private static let mostElements = 5_000
    private static let deepest = 40
    private static let longestSay = 300

    private enum Frame {
        case kept(String)
        case unwrapped(String)
        case skipped(String)

        var name: String {
            switch self {
            case .kept(let name), .unwrapped(let name), .skipped(let name): name
            }
        }

        var isSkipped: Bool {
            if case .skipped = self { true } else { false }
        }

        var isKept: Bool {
            if case .kept = self { true } else { false }
        }
    }

    private enum State {
        case beforeRoot
        case inRoot
        case closed
    }

    private struct Child {
        var markup = ""
        var say: String?
    }

    private let mostCharacters: Int
    private var tokenizer = SVGTokenizer()
    private var frames: [Frame] = []
    private var state = State.beforeRoot
    private var child = Child()
    private var ready: [SVGPart] = []
    private var steps = 0
    private var elements = 0

    private var isInsideKept: Bool {
        frames.contains(where: \.isKept)
    }

    init(mostCharacters: Int = Self.mostCharacters) {
        self.mostCharacters = mostCharacters
    }

    // True once the root's own closing tag was read: an SVG that stops before it is not a whole drawing.
    var isClosed: Bool {
        state == .closed
    }

    // Reads what came in; the text after the root's closing tag is given back, for the reader of what follows it.
    mutating func add(_ text: String) throws -> String {
        guard state != .closed else { return text }
        tokenizer.add(text)
        return try pump()
    }

    mutating func end() throws {
        tokenizer.end()
        _ = try pump()
    }

    mutating func nextPart() -> SVGPart? {
        ready.isEmpty ? nil : ready.removeFirst()
    }

    private mutating func pump() throws -> String {
        guard tokenizer.byteCount <= mostCharacters else { throw DrawingError.tooLarge }
        while state != .closed, let token = tokenizer.next() {
            try read(token)
        }
        return state == .closed ? tokenizer.takeRemainder() : ""
    }

    private mutating func read(_ token: SVGToken) throws {
        switch (state, token) {
        case (.beforeRoot, .start(let tag)) where tag.name == "svg":
            state = tag.isSelfClosing ? .closed : .inRoot
        case (.inRoot, .start(let tag)):
            try open(tag)
        case (.inRoot, .end(let name)):
            close(name)
        case (.inRoot, .text(let text)):
            addText(text)
        default:
            break
        }
    }

    private mutating func open(_ tag: SVGTag) throws {
        guard frames.count < Self.deepest else { throw DrawingError.tooLarge }
        let frame = try frame(for: tag)
        if frame.isKept {
            elements += 1
            guard elements <= Self.mostElements else { throw DrawingError.tooLarge }
            child.markup += serialized(tag)
        }
        guard !tag.isSelfClosing else {
            if frame.isKept, !isInsideKept {
                endChild()
            }
            return
        }
        frames.append(frame)
    }

    private mutating func frame(for tag: SVGTag) throws -> Frame {
        if frames.last?.isSkipped == true {
            return .skipped(tag.name)
        }
        if SVGAllowList.unwrapped.contains(tag.name) {
            return .unwrapped(tag.name)
        }
        guard SVGAllowList.elements.contains(tag.name) else { return .skipped(tag.name) }
        return isInsideKept ? .kept(tag.name) : try topLevelFrame(for: tag)
    }

    // Only a step group, or a definition a step uses, may stand at the top; any other shape there belongs to no step.
    private mutating func topLevelFrame(for tag: SVGTag) throws -> Frame {
        if SVGAllowList.definitions.contains(tag.name) {
            return .kept(tag.name)
        }
        guard tag.name == "g", let say = tag.value(of: "data-say") else { return .skipped(tag.name) }
        let sentence = say.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !sentence.isEmpty, sentence.count <= Self.longestSay else { throw DrawingError.unreadableLine }
        child.say = sentence
        return .kept(tag.name)
    }

    private func serialized(_ tag: SVGTag) -> String {
        var markup = "<" + tag.name
        if let say = child.say, !isInsideKept {
            markup += " data-step=\"\(steps + 1)\" data-say=\"\(SVGText.escaped(say, inAttribute: true))\""
        }
        for attribute in SVGAllowList.cleaned(tag.attributes, on: tag.name) {
            markup += " \(attribute.name)=\"\(SVGText.escaped(attribute.value, inAttribute: true))\""
        }
        return markup + (tag.isSelfClosing ? "/>" : ">")
    }

    private mutating func close(_ name: String) {
        if name == "svg" {
            // An svg inside the drawing is dropped, and its own closing tag is not the root's.
            if let nested = frames.lastIndex(where: { $0.name == "svg" }) {
                closeFrames(downTo: nested)
                return
            }
            // A closing tag inside something else dropped is not the root's either; groups never closed are not shown.
            guard !frames.contains(where: \.isSkipped) else { return }
            frames = []
            child = Child()
            state = .closed
            return
        }
        guard let index = frames.lastIndex(where: { $0.name == name }) else { return }
        closeFrames(downTo: index)
    }

    private mutating func closeFrames(downTo index: Int) {
        while frames.count > index {
            if case .kept(let name) = frames.removeLast() {
                child.markup += "</\(name)>"
            }
            if !isInsideKept {
                endChild()
            }
        }
    }

    private mutating func addText(_ text: String) {
        guard case .kept(let name)? = frames.last, name == "text" || name == "tspan" else { return }
        child.markup += SVGText.escaped(SVGText.decoded(text))
    }

    private mutating func endChild() {
        guard !child.markup.isEmpty else { return }
        if let say = child.say {
            ready.append(.step(DrawingStep(say: say, markup: child.markup)))
            steps += 1
        } else {
            ready.append(.definitions(child.markup))
        }
        child = Child()
    }
}
