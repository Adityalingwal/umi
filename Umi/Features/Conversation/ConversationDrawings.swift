import Foundation
import OSLog

// The drawings of a chat: kept with the answer that drew them, and read again for a replay, an edit or a question.
extension Conversation {
    func drawings(inChat chatID: UUID) -> [ChatDrawing] {
        (shelf.messages(of: chatID) ?? []).compactMap(\.drawing)
    }

    // True when the drawing was put on the chat's newest answer. Its title and counts go to the log, never its content.
    @discardableResult
    func keepDrawing(_ svg: Data, as drawing: ChatDrawing, underAnswerIn chatID: UUID) -> Bool {
        guard shelf.keepDrawing(svg, as: drawing, underAnswerIn: chatID) else {
            logger.notice("A drawing was not kept: its chat has no answer for it")
            return false
        }
        chatsWithUnwrittenAnswers.remove(chatID)
        shelf.save(chatID)
        logger.notice("A drawing was kept with its answer: \(svg.count, privacy: .public) bytes")
        #if DEBUG
        logger.notice("A drawing was kept in chat \(chatID, privacy: .public): \(drawing.id, privacy: .public)")
        #endif
        return true
    }

    func drawingFile(_ drawingID: UUID, inChat chatID: UUID) async -> Data? {
        await shelf.drawingFile(drawingID, inChat: chatID)
    }

    func hasDrawingFile(_ drawingID: UUID, inChat chatID: UUID) async -> Bool {
        await shelf.hasDrawingFile(drawingID, inChat: chatID)
    }
}
