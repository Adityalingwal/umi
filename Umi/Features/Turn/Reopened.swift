import Foundation

// What a show-again by voice shows once the brain's sentence is said: a kept drawing, else a kept 3D model.
enum Reopened {
    case drawing(SavedDrawing)
    case model(ChatDrawing)

    // With no kept drawing of that title, the board that was opened for a drawing goes back and the kept 3D model of
    // that title is the one shown.
    static func of(_ title: String, board: Board, chatID: UUID, models: ChatModels?) throws -> Reopened {
        do {
            return .drawing(try board.reopen(title, forChat: chatID))
        } catch DrawingError.noDiagram {
            guard let model = models?.kept.named(title) else { throw DrawingError.noDiagram }
            board.stop()
            return .model(model)
        }
    }
}
