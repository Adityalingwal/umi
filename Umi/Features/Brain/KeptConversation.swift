import Foundation

// What a kept conversation (the Claude CLI's one process, Codex's one thread) has been given, and the rule for when it
// answers the next question: the chat, where the window of exchanges started, how many exchanges the window held at its
// last question, and the context it last got.
final class KeptConversation {
    let chatID: UUID
    private let windowStart: Int
    private var exchanges: Int
    var context = KeptContext()
    // True from a question's start until its turn was read to its end: a conversation is never told the next question
    // before.
    var isAnswering = false
    private(set) var lastTurnCarriedDocument: Bool

    init(for question: BrainQuestion) {
        chatID = question.chatID
        windowStart = question.windowStart
        exchanges = question.windowExchanges
        lastTurnCarriedDocument = question.frontDocument?.carriesContent == true
    }

    // Nil when the conversation can answer the question: it is the question's chat, it runs, the window starts where
    // it started and holds exactly the exchange its last answer made on top of what it held then, and the given
    // files' texts are the same as at its last question.
    func reasonNotToAnswer(_ question: BrainQuestion, isRunning: Bool) -> KeptStartReason? {
        guard chatID == question.chatID else { return .otherChat }
        guard isRunning else { return .notRunning }
        guard windowStart == question.windowStart else { return .windowMoved }
        guard question.windowExchanges == exchanges + 1 else {
            return question.windowExchanges == exchanges ? .askedAgain : .answeredElsewhere
        }
        guard context.givesSameFiles(as: question) else { return .filesChanged }
        return nil
    }

    func continues(with question: BrainQuestion) {
        exchanges = question.windowExchanges
        lastTurnCarriedDocument = question.frontDocument?.carriesContent == true
    }
}
