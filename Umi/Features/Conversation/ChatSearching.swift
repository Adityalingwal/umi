import Foundation

// The kept chats as the search box sees them: what it finds, and when a chat, or every chat, was deleted.
struct ChatSearching {
    let shelf: ChatShelf

    var deletionCount: Int {
        shelf.deletionCount
    }

    // Read live: a result shown before an archive or a restore is not read again.
    func isArchived(_ chatID: UUID) -> Bool {
        shelf.marks(of: chatID).isArchived
    }

    // Nil when the chats store did not open.
    func search(_ query: ChatSearchQuery) async throws -> ChatSearchResults? {
        try await shelf.search(query)
    }
}
