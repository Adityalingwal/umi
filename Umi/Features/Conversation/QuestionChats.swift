import Foundation

// Which chat a question goes to. A spoken question starts at key-down, so its chat is noted then and its words come
// later; a new hold replaces it, and first stops the question before it. A typed question is sent with the chat current
// at Send; one sent before the chats were read, in the empty chat that stood then, goes to the chat current after.
struct QuestionChats {
    private(set) var spokenQuestionChat: UUID?
    private var chatBeforeLoad: UUID?

    mutating func spokenQuestionStarted(in chatID: UUID) {
        spokenQuestionChat = chatID
    }

    mutating func loaded(replacing chatID: UUID) {
        chatBeforeLoad = chatID
    }

    mutating func cleared() {
        spokenQuestionChat = nil
    }

    func typedQuestionChat(sentIn chatID: UUID, current: UUID) -> UUID {
        chatID == chatBeforeLoad ? current : chatID
    }
}
