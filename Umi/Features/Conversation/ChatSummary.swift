import Foundation

// A chat as the left column lists it: until the brain names chats, the first words of its first question stand for it.
nonisolated struct ChatSummary: Identifiable, Equatable, Sendable {
    private static let longestName = 80

    let id: UUID
    let name: String
    let lastActivity: Date

    init(id: UUID, firstWords text: String, lastActivity: Date) {
        self.id = id
        let words = text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        name = words.count > Self.longestName ? String(words.prefix(Self.longestName)) : words
        self.lastActivity = lastActivity
    }

    // A failure line is for this run only, so it is no activity of the kept chat.
    init?(id: UUID, messages: [ChatMessage]) {
        let kept = messages.filter { !$0.isFailureLine }
        guard let last = kept.map(\.time).max() else { return nil }
        let first = kept.first { $0.author == .user } ?? kept[0]
        self.init(id: id, firstWords: first.text, lastActivity: last)
    }
}
