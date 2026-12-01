import Foundation

// A chat's name as the rest of the app gives it: the brain's, from an answer in the chat, and the user's, from the
// chat's row.
struct ChatNaming {
    let shelf: ChatShelf
    let log: ChatStoreLog

    func needsName(_ chatID: UUID) -> Bool {
        shelf.needsName(chatID)
    }

    // Given once the answer that wrote it kept an exchange. A name for a chat that has one already, such as one the
    // user gave while the answer ran, or for a chat no longer here, is not used.
    func nameByBrain(_ name: String, inChat chatID: UUID) {
        log.named(chatID, isUsed: shelf.nameByBrain(chatID, name))
    }

    // Only the name changes in the store; the chat's messages are not read or written.
    func rename(_ chat: ChatSummary, to name: String) {
        guard shelf.rename(chat, to: name) else { return }
        log.renamed(chat.id)
    }
}
