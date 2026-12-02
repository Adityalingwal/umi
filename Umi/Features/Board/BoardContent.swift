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
    // The 3D model on the board, which takes the place of the drawing.
    private(set) var model: ModelScene?
    private var modelSentences: [String] = []

    var summary: String {
        model != nil ? modelSentences.joined(separator: " ") : shown.pieces.compactMap(\.say).joined(separator: " ")
    }

    var isEmpty: Bool {
        shown.pieces.allSatisfy { $0.say == nil }
    }

    func startDrawing() {
        dropModel()
        shown = ShownDrawing()
        isWaiting = true
    }

    // The model's page loads on the board, behind the waiting look, until its first step shows.
    func startModel(_ scene: ModelScene) {
        dropModel()
        shown = ShownDrawing()
        model = scene
        isWaiting = true
    }

    func modelLoaded(sentences: [String]) {
        modelSentences = sentences
    }

    func modelShowing() {
        model?.uncover()
        isWaiting = false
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
        dropModel()
        shown = ShownDrawing(pieces: drawing.definitions.map { ShownPiece(markup: $0, say: nil, fades: false) }
            + drawing.steps.map { ShownPiece(markup: $0.markup, say: $0.say, fades: false) })
        isWaiting = false
    }

    func clear() {
        dropModel()
        shown = ShownDrawing()
        isWaiting = false
    }

    private func dropModel() {
        model?.stop()
        model = nil
        modelSentences = []
    }
}
