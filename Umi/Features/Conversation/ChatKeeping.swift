import Foundation

// A chat's place in the left column as the user changes it from the chat's row: pinned, archived, restored or deleted.
// Archiving or deleting the current chat leaves an empty new chat current.
extension Conversation {
    func pin(_ chatID: UUID) {
        shelf.mark(chatID, { $0.pin($1) }, logging: "A chat was pinned")
    }

    func unpin(_ chatID: UUID) {
        shelf.mark(chatID, { $0.unpin($1) }, logging: "A chat was unpinned")
    }

    func archive(_ chatID: UUID) {
        guard shelf.mark(chatID, { $0.archive($1) }, logging: "A chat was archived") else { return }
        if chatID == currentChatID {
            startNewChat(replacingCurrent: true)
        }
    }

    func restore(_ chatID: UUID) {
        shelf.mark(chatID, { $0.restore($1) }, logging: "A chat was restored")
    }

    // A running answer in it was stopped first, so nothing of it is written after. Its jobs keep their own folders.
    func delete(_ chatID: UUID) {
        if chatID == currentChatID {
            startNewChat(replacingCurrent: true)
        }
        drafts.forget(chatID)
        nextStepBook.remove(fromChat: chatID)
        chatsWithUnwrittenAnswers.remove(chatID)
        shelf.delete(chatID)
    }

    // Nil while the window is closed or shows a job's page or Settings. The chat it shows never gets the dot.
    func windowShows(_ chatID: UUID?) {
        shelf.show(chatID)
    }
}
