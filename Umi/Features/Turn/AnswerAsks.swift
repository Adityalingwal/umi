// What an answer asked of its chats besides answering: a name for its own chat, and a new chat. Each is used only once
// the question ends with a kept exchange; the new chat only when the answer also ran to its end, not stopped while it
// was still being said.
struct AnswerAsks {
    var chatName: String?
    var newChat: NewChatRequest?

    var stopped: AnswerAsks {
        AnswerAsks(chatName: chatName, newChat: nil)
    }

    // After a second ask for the front window's document, the answer the user gets decides, else the first.
    func after(_ second: AnswerAsks) -> AnswerAsks {
        AnswerAsks(chatName: second.chatName ?? chatName, newChat: second.newChat ?? newChat)
    }
}
