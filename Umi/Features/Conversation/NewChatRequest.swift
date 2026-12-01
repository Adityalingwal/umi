import Foundation

// What an answer asked for when the user asked for a new chat: an empty one, or one that starts from a note the answer
// wrote from the chat it was asked in, with the files of that chat the user named.
nonisolated struct NewChatRequest: Equatable, Sendable {
    // A note longer than this is a slip, not a short note: the new chat starts empty.
    static let longestNote = 2_000

    let note: String?
    // As the answer wrote them.
    let fileNames: [String]

    init(note: String?, fileNames: [String]) {
        let text = note?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        self.note = text.isEmpty || text.count > Self.longestNote ? nil : text
        self.fileNames = self.note == nil ? [] : fileNames
    }

    // The newest file of each name (case aside) among the chat's answered questions and its own note; a name the chat
    // has no file of is left out.
    func files(in messages: [ChatMessage]) -> [SentFile] {
        let offered = messages.indices.reversed().flatMap { index -> [SentFile] in
            let message = messages[index]
            let isAnswered = index + 1 < messages.endIndex && messages[index + 1].isAnswer
            return message.note != nil || (message.author == .user && isAnswered) ? message.files : []
        }
        var taken: [SentFile] = []
        for name in fileNames {
            guard let file = offered.first(where: { $0.name.caseInsensitiveCompare(name) == .orderedSame }),
                  !taken.contains(where: { $0.id == file.id }) else { continue }
            taken.append(file)
        }
        return taken
    }
}
