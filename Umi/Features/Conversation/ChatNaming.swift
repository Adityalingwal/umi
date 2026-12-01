import Foundation

// A chat's name as the rest of the app gives it: the brain's, from an answer in the chat, and the user's, from the
// chat's row.
struct ChatNaming {
    let shelf: ChatShelf
    let log: ChatStoreLog

    func needsName(_ chatID: UUID) -> Bool {
        shelf.needsName(chatID)
    }

    // A name for a chat that has one already, or for a chat no longer here, is not used.
    func nameByBrain(_ name: String, inChat chatID: UUID) {
        log.named(chatID, isUsed: shelf.nameByBrain(chatID, name))
    }

    // A chat not opened in this run is read first, so its save writes its messages again with the new name.
    func rename(_ chat: ChatSummary, to name: String) async {
        guard await shelf.read(chat.id), shelf.rename(chat, to: name) else { return }
        shelf.save(chat.id)
        log.renamed(chat.id)
    }
}
