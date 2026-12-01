import Foundation

// The names chats were given, by the brain in an answer or by the user from the chat's row. A chat with none is listed
// by the first words of its first question. The brain names only a chat that has no name, so a name the user gave is
// never changed by a later answer; the user may rename any chat.
nonisolated struct ChatNames {
    static let longest = 80

    private var names: [UUID: String]

    init(_ chats: [ChatSummary] = []) {
        names = Dictionary(chats.compactMap { chat in chat.givenName.map { (chat.id, $0) } }) { first, _ in first }
    }

    // One line, cut at the longest a row needs; nil when nothing is left.
    static func oneLine(_ text: String) -> String? {
        let words = text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        guard !words.isEmpty else { return nil }
        return words.count > longest ? String(words.prefix(longest)) : words
    }

    func name(of chatID: UUID) -> String? {
        names[chatID]
    }

    func needsName(_ chatID: UUID) -> Bool {
        names[chatID] == nil
    }

    // True when the brain's name was taken: the chat had none, and the name is not empty.
    mutating func nameByBrain(_ chatID: UUID, _ text: String) -> Bool {
        guard needsName(chatID), let name = Self.oneLine(text) else { return false }
        names[chatID] = name
        return true
    }

    // True when the name changed; an empty name, or the one the row already shows, changes nothing.
    mutating func rename(_ chat: ChatSummary, to text: String) -> Bool {
        guard let name = Self.oneLine(text), name != chat.name else { return false }
        names[chat.id] = name
        return true
    }

    mutating func forget(_ chatID: UUID) {
        names[chatID] = nil
    }

    mutating func removeAll() {
        names.removeAll()
    }
}
