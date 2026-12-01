// What an answer asked of its chats besides answering: a name for its own chat, a new chat, and the questions the user
// may ask next. Each comes only from an answer whose text ended as it should, and is used only once the question ends
// with a kept exchange; how far the answer was said aloud does not matter.
struct AnswerAsks {
    var chatName: String?
    var newChat: NewChatRequest?
    var nextSteps: [String] = []

    // After a second ask for the front window's document, the answer the user gets decides, else the first.
    func after(_ second: AnswerAsks) -> AnswerAsks {
        AnswerAsks(
            chatName: second.chatName ?? chatName, newChat: second.newChat ?? newChat, nextSteps: second.nextSteps
        )
    }
}
