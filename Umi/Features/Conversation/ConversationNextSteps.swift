import Foundation
import OSLog

// The follow-up questions under a chat's newest answer, for this run only. A question asked in the chat, typed, spoken
// or clicked, removes them at once; a chat deleted takes them with it.
extension Conversation {
    // The current chat's, while its newest message is the answer they came with and the switch is on.
    var nextSteps: [String] {
        guard nextStepSwitch.isOn else { return [] }
        return drafts.nextSteps.questions(ofChat: currentChatID, endingWith: messages.last?.id)
    }

    // Lands in the question's own chat, whatever chat is open.
    func showNextSteps(_ questions: [String], after question: QuestionPlace) {
        guard let messages = shelf.messages(of: question.chatID),
              let index = messages.firstIndex(where: { $0.id == question.messageID }),
              index + 1 < messages.endIndex, messages[index + 1].isAnswer else { return }
        drafts.nextSteps.set(questions, after: messages[index + 1].id, inChat: question.chatID)
        logger.notice("The answer's next steps show under it, for this run only: \(questions.count, privacy: .public)")
    }

    // True for the first click on a suggestion the current chat offers, which removes them all.
    func takeNextStep(_ question: String) -> Bool {
        guard nextSteps.contains(question) else { return false }
        guard drafts.nextSteps.take(question, fromChat: currentChatID) else { return false }
        logger.notice("A next step was clicked")
        return true
    }
}
