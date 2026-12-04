import Foundation

// The one process that answers the chat in use, with what it has been given.
final class ClaudeKeptProcess {
    let process: ClaudeProcess
    private let conversation: KeptConversation

    init(process: ClaudeProcess, for question: BrainQuestion) {
        self.process = process
        conversation = KeptConversation(for: question)
    }

    var chatID: UUID { conversation.chatID }
    var lastTurnCarriedDocument: Bool { conversation.lastTurnCarriedDocument }

    var context: KeptContext {
        get { conversation.context }
        set { conversation.context = newValue }
    }

    var isAnswering: Bool {
        get { conversation.isAnswering }
        set { conversation.isAnswering = newValue }
    }

    func reasonNotToAnswer(_ question: BrainQuestion) -> KeptStartReason? {
        conversation.reasonNotToAnswer(question, isRunning: process.isUsable)
    }

    func continues(with question: BrainQuestion) {
        conversation.continues(with: question)
    }
}
