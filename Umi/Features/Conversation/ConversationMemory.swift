import Foundation
import OSLog

// What Umi did with its memory while it answered, kept with the answer like a drawing is.
extension Conversation {
    // Nil while the store is not open: the memory then lives for this run.
    var memoryDatabase: MemoryDatabase? {
        shelf.database?.memory
    }

    // The lines go under the answer to the question, which must be kept; a card answered later adds to those already
    // there. Counts only go to the log.
    func keepMemoryLines(_ lines: [String], underAnswerTo question: QuestionPlace, addingToThoseKept: Bool = false) {
        guard !lines.isEmpty, let messages = shelf.messages(of: question.chatID),
              let index = messages.firstIndex(where: { $0.id == question.messageID }),
              index + 1 < messages.endIndex, messages[index + 1].isAnswer else {
            logger.notice("Memory lines were not kept: the question has no kept answer")
            return
        }
        shelf.change(question.chatID) {
            let kept = addingToThoseKept ? $0[index + 1].memoryLines : []
            $0[index + 1].memoryLines = kept + lines.filter { !kept.contains($0) }
        }
        chatsWithUnwrittenAnswers.remove(question.chatID)
        shelf.save(question.chatID)
        logger.notice("Memory lines were kept with the answer: \(lines.count, privacy: .public)")
    }
}
