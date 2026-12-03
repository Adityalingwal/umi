// What an answer asked of its chats besides answering: a name for its own chat, a new chat, and the questions the user
// may ask next. Each comes only from an answer whose text ended as it should, and is used only once the question ends
// with a kept exchange; how far the answer was said aloud does not matter to the name and the new chat, but an answer
// stopped while it was still being said shows no next steps.
struct AnswerAsks {
    var chatName: String?
    var newChat: NewChatRequest?
    var nextSteps: [String] = []
    // What the answer asked of the memory, and what the memory was when the question was asked (nil when it was off
    // then): the changes are made only if the memory is still as the question found it, and the card of an offer shows
    // only if no turn began since.
    var memoryChanges: [MemoryChange] = []
    var memoryStamp: MemoryOffers.Stamp?

    // After a second ask for the front window's document, the answer the user gets decides, else the first.
    func after(_ second: AnswerAsks) -> AnswerAsks {
        AnswerAsks(
            chatName: second.chatName ?? chatName,
            newChat: second.newChat ?? newChat,
            nextSteps: second.nextSteps,
            memoryChanges: second.memoryChanges.isEmpty ? memoryChanges : second.memoryChanges,
            memoryStamp: memoryStamp
        )
    }
}
