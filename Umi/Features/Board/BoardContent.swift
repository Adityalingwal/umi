import Foundation
import Observation

struct ShownPiece {
    let markup: String
    // The sentence of a step; none for the definitions the steps use.
    let say: String?
    let fades: Bool
}

struct ShownDrawing {
    let id = UUID()
    var pieces: [ShownPiece] = []
}

@Observable
final class BoardContent {
    private(set) var shown = ShownDrawing()
    private(set) var isWaiting = false

    var summary: String {
        shown.pieces.compactMap(\.say).joined(separator: " ")
    }

    var isEmpty: Bool {
        shown.pieces.allSatisfy { $0.say == nil }
    }

    func startDrawing() {
        shown = ShownDrawing()
        isWaiting = true
    }

    func startEditing(_ drawing: Drawing) {
        show(drawing)
        isWaiting = true
    }

    // The steps the voice has reached. An edit's first steps hold what stays, so they replace the old drawing at once.
    func reveal(_ reveal: DrawingDraft.Reveal, replacing: Bool) {
        if replacing {
            shown = ShownDrawing()
        }
        shown.pieces += reveal.definitions.map { ShownPiece(markup: $0, say: nil, fades: false) }
        shown.pieces += reveal.steps.map { ShownPiece(markup: $0.markup, say: $0.say, fades: !replacing) }
        isWaiting = false
    }

    func show(_ drawing: Drawing) {
        shown = ShownDrawing(pieces: drawing.definitions.map { ShownPiece(markup: $0, say: nil, fades: false) }
            + drawing.steps.map { ShownPiece(markup: $0.markup, say: $0.say, fades: false) })
        isWaiting = false
    }

    func clear() {
        shown = ShownDrawing()
        isWaiting = false
    }
}
