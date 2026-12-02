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

    var title: String {
        didSet { isNamed = true }
    }
    private(set) var isNamed: Bool
    let isEdit: Bool
    private(set) var steps: [DrawingStep] = []
    private(set) var revealedSteps = 0
    private(set) var isRead = false
    private(set) var failsAtSentence: Int?
    private var definitions: [String] = []
    private var revealedDefinitions = 0

    init(title: String?, isEdit: Bool = false) {
        self.title = title ?? Self.untitled
        isNamed = title != nil
        self.isEdit = isEdit
    }

    var isComplete: Bool {
        isRead && failsAtSentence == nil && revealedSteps == steps.count && !steps.isEmpty
    }

    var drawing: Drawing {
        Drawing(title: title, definitions: definitions, steps: steps)
    }

    var shownDrawing: Drawing {
        Drawing(title: title, definitions: definitions, steps: Array(steps.prefix(revealedSteps)))
    }

    mutating func add(_ step: DrawingStep) {
        steps.append(step)
    }

    mutating func addDefinitions(_ markup: String) {
        definitions.append(markup)
    }

    mutating func reveal(sentences count: Int) -> Reveal {
        let target = min(count, steps.count)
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

    mutating func fail() {
        failsAtSentence = failsAtSentence ?? steps.count
    }
}
