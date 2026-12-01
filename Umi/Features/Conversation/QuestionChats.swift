import Foundation

// Which chat a question goes to. A spoken question starts at key-down, so its chat is noted then, with whether the
// 30-minute rule has it start a new chat, and its words come later; a new hold replaces it, and first stops the
// question before it. A typed question is sent with the chat current at Send. A question asked before the chats were
// read was asked in the empty chat that stood then; it belongs to the chat that was current at quit, once that chat is
// read.
struct QuestionChats {
    private var spokenQuestionStart: UUID?
    private(set) var spokenQuestionStartsNewChat = false
    private var chatBeforeLoad: (empty: UUID, restored: UUID)?

    var spokenQuestionChat: UUID? {
        spokenQuestionStart.map(chat(askedIn:))
    }

    mutating func spokenQuestionStarted(in chatID: UUID, startingNewChat: Bool) {
        spokenQuestionStart = chatID
        spokenQuestionStartsNewChat = startingNewChat
    }

    // A hold begun in a chat whose answer then started a new chat goes to the new chat, which is current now.
    mutating func moveSpokenQuestion(from oldChat: UUID, to newChat: UUID) {
        guard spokenQuestionChat == oldChat else { return }
        spokenQuestionStart = newChat
        spokenQuestionStartsNewChat = false
    }

    mutating func loaded(replacing emptyChat: UUID, with restoredChat: UUID) {
        chatBeforeLoad = (emptyChat, restoredChat)
    }

    mutating func cleared() {
        spokenQuestionStart = nil
        spokenQuestionStartsNewChat = false
    }

    func chat(askedIn chatID: UUID) -> UUID {
        chatID == chatBeforeLoad?.empty ? chatBeforeLoad?.restored ?? chatID : chatID
    }
}
