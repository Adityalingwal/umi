import Foundation
import OSLog

// The drawings of a chat: kept with the answer that drew them, and read again for a replay, an edit or a question.
extension Conversation {
    func drawings(inChat chatID: UUID) -> [ChatDrawing] {
        (shelf.messages(of: chatID) ?? []).compactMap(\.drawing)
    }

    // True when the drawing, or 3D model, was put on the chat's newest answer, or on the answer to the question
    // `toQuestion`. Its counts go to the log, never its title or content.
    @discardableResult
    func keepDrawing(
        _ file: Data,
        as drawing: ChatDrawing,
        underAnswerIn chatID: UUID,
        toQuestion asked: ChatMessage.ID? = nil
    ) -> Bool {
        let kind = drawing.isModel ? "3D model" : "drawing"
        guard shelf.keepDrawing(file, as: drawing, underAnswerIn: chatID, toQuestion: asked) else {
            logger.notice("A \(kind, privacy: .public) was not kept: its chat has no answer for it")
            return false
        }
        chatsWithUnwrittenAnswers.remove(chatID)
        shelf.save(chatID)
        logger.notice("A \(kind, privacy: .public) was kept with its answer: \(file.count, privacy: .public) bytes")
        #if DEBUG
        logger.notice(
            "A \(kind, privacy: .public) was kept in chat \(chatID, privacy: .public): \(drawing.id, privacy: .public)"
        )
        #endif
        return true
    }

    func drawingFile(_ drawingID: UUID, inChat chatID: UUID, isModel: Bool = false) async -> Data? {
        await shelf.drawingFile(drawingID, inChat: chatID, isModel: isModel)
    }

    func hasDrawingFile(_ drawingID: UUID, inChat chatID: UUID, isModel: Bool = false) async -> Bool {
        await shelf.hasDrawingFile(drawingID, inChat: chatID, isModel: isModel)
    }

    // The chat's kept 3D models, oldest first.
    func models(inChat chatID: UUID) -> [ChatDrawing] {
        drawings(inChat: chatID).filter(\.isModel)
    }
}
