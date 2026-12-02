import Foundation

// What the board knows of one chat's drawings: the one it holds now, and the ones the chat has kept, oldest first.
struct ChatDrawings {
    // The drawing on the board, shown or closed, which "change this" changes.
    struct Held {
        let id: UUID
        let drawing: Drawing
        // Stopped or failed while it was drawn: the next question may correct it.
        let isStopped: Bool
    }

    var held: Held?
    var saved: [SavedDrawing] = []

    // The newest kept drawing with this title.
    func saved(named title: String) -> SavedDrawing? {
        saved.last { $0.isNamed(title) }
    }

    // The drawing an edit starts from: the one named, which must exist, else the board's, else the newest kept.
    func base(named title: String?) -> Held? {
        if let title {
            return saved(named: title).map { Held(id: $0.id, drawing: $0.drawing, isStopped: false) }
        }
        if let held {
            return held
        }
        return saved.last.map { Held(id: $0.id, drawing: $0.drawing, isStopped: false) }
    }

    mutating func keep(_ drawing: SavedDrawing) {
        saved.removeAll { $0.id == drawing.id }
        saved.append(drawing)
    }
}
