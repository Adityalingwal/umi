import Foundation

struct DrawingDraft {
    struct Reveal {
        let definitions: [String]
        let steps: [DrawingStep]
        // The first steps of an edit replace the drawing it started from.
        let isFirst: Bool

        var isEmpty: Bool {
            definitions.isEmpty && steps.isEmpty
        }
    }

    private static let untitled = "Umi Board"

    // The id the drawing is kept under, once it is kept.
    let id = UUID()
    var title: String
    let isEdit: Bool
    // A 3D model's steps: their markup is empty, the page itself shows each step.
    let isModel: Bool
    // A kept drawing shown again, step by step with the voice: it is not kept a second time.
    let replaying: SavedDrawing?
    private(set) var steps: [DrawingStep] = []
    private(set) var revealedSteps = 0
    private(set) var isRead = false
    private(set) var failsAtPiece: Int?
    // The voice piece each step is spoken in, so a piece of another line before it does not reveal it early.
    private var pieces: [Int] = []
    private var definitions: [String] = []
    private var revealedDefinitions = 0

    init(title: String?, isEdit: Bool = false, isModel: Bool = false, replaying: SavedDrawing? = nil) {
        self.title = title ?? Self.untitled
        self.isEdit = isEdit
        self.isModel = isModel
        self.replaying = replaying
    }

    var isComplete: Bool {
        isRead && failsAtPiece == nil && revealedSteps == steps.count && !steps.isEmpty
    }

    var drawing: Drawing {
        Drawing(title: title, definitions: definitions, steps: steps)
    }

    var shownDrawing: Drawing {
        Drawing(title: title, definitions: definitions, steps: Array(steps.prefix(revealedSteps)))
    }

    mutating func add(_ step: DrawingStep, piece: Int) {
        steps.append(step)
        pieces.append(piece)
    }

    mutating func addDefinitions(_ markup: String) {
        definitions.append(markup)
    }

    // The steps whose voice pieces have started, `count` pieces in all.
    mutating func reveal(sentences count: Int) -> Reveal {
        let target = pieces.prefix { $0 < count }.count
        let isFirst = revealedSteps == 0
        let revealed = target > revealedSteps ? Array(steps[revealedSteps..<target]) : []
        revealedSteps = max(revealedSteps, target)
        let newDefinitions = Array(definitions[revealedDefinitions...])
        revealedDefinitions = definitions.count
        return Reveal(definitions: newDefinitions, steps: revealed, isFirst: isFirst)
    }

    mutating func endReading() {
        isRead = true
    }

    mutating func fail(atPiece piece: Int) {
        failsAtPiece = failsAtPiece ?? piece
    }
}
