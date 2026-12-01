import Foundation

// What the views and the question read of the chats.
extension Conversation {
    var waitingFiles: [WaitingFile] {
        drafts.files.files(of: currentChatID)
    }

    var chats: [ChatSummary] {
        shelf.summaries(alsoListing: currentChatID)
    }

    // Only the chat's own exchanges, each with the time its question was asked.
    func exchanges(inChat chatID: UUID) -> [Exchange] {
        Exchange.latest(in: shelf.messages(of: chatID) ?? [])
    }
}
