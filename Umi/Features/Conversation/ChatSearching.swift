import Foundation

// The kept chats as the search box sees them: what it finds, and when Clear chat took every chat away.
struct ChatSearching {
    let shelf: ChatShelf

    var clearCount: Int {
        shelf.clearCount
    }

    // Nil when the chats store did not open.
    func search(_ query: ChatSearchQuery) async throws -> ChatSearchResults? {
        try await shelf.search(query)
    }
}
