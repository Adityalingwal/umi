import Foundation

// Every chat's marks for this run, and the one rule for each. A chat pinned later goes below the earlier pins. A
// question asked in an archived chat brings it back. The dot: a line of Umi's saved into a chat the open window does
// not show; an answer to a spoken question, and the note its request made, were heard, so they leave none. Showing the
// chat in the open window clears it.
nonisolated struct ChatMarkBook {
    enum Landing {
        case restored
        case dotted
    }

    private var marks: [UUID: ChatMarks]
    // Nil while the window is closed or shows a job's page or Settings.
    private(set) var shownChat: UUID?

    init(_ chats: [ChatSummary] = [], shownChat: UUID? = nil) {
        self.shownChat = shownChat
        marks = Dictionary(chats.map { ($0.id, $0.marks) }) { first, _ in first }
    }

    func marks(of chatID: UUID) -> ChatMarks {
        marks[chatID] ?? ChatMarks()
    }

    // True when the marks changed.
    mutating func pin(_ chatID: UUID) -> Bool {
        guard !marks(of: chatID).isPinned else { return false }
        let lastPin = marks.values.compactMap(\.pinOrder).max() ?? 0
        return change(chatID) { $0.pinOrder = lastPin + 1 }
    }

    mutating func unpin(_ chatID: UUID) -> Bool {
        change(chatID) { $0.pinOrder = nil }
    }

    mutating func archive(_ chatID: UUID) -> Bool {
        change(chatID) { $0.isArchived = true }
    }

    mutating func restore(_ chatID: UUID) -> Bool {
        change(chatID) { $0.isArchived = false }
    }

    // The chat whose dot went, when it had one.
    mutating func show(_ chatID: UUID?) -> UUID? {
        shownChat = chatID
        guard let chatID, change(chatID, { $0.hasDot = false }) else { return nil }
        return chatID
    }

    mutating func land(_ message: ChatMessage, in chatID: UUID) -> Landing? {
        if message.author == .user {
            return restore(chatID) ? .restored : nil
        }
        let isHeard = message.way == .spoken && message.madeFiles == nil
        guard !isHeard, chatID != shownChat, change(chatID, { $0.hasDot = true }) else { return nil }
        return .dotted
    }

    mutating func forget(_ chatID: UUID) {
        marks[chatID] = nil
    }

    mutating func removeAll() {
        marks.removeAll()
    }

    private mutating func change(_ chatID: UUID, _ change: (inout ChatMarks) -> Void) -> Bool {
        let old = marks(of: chatID)
        var new = old
        change(&new)
        guard new != old else { return false }
        marks[chatID] = new
        return true
    }
}
