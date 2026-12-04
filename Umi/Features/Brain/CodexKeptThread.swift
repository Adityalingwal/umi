import Foundation

// The one thread that answers the chat in use, with what it has been given.
final class CodexKeptThread {
    let thread: CodexThread
    let conversation: KeptConversation

    init(thread: CodexThread, for question: BrainQuestion) {
        self.thread = thread
        conversation = KeptConversation(for: question)
    }

    func reasonNotToAnswer(_ question: BrainQuestion) -> KeptStartReason? {
        conversation.reasonNotToAnswer(question, isRunning: thread.connection.isRunning)
    }
}
