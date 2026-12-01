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

    // Of the files the request was asked with, the one each name (case aside) means. A name that two different files
    // share, such as two pasted pictures, is not clear, so it takes none of them; a name of no file takes nothing.
    func files(offered: [SentFile]) -> (taken: [SentFile], unclear: Int) {
        var taken: [SentFile] = []
        var unclear = 0
        for name in fileNames {
            let named = offered.filter { $0.name.caseInsensitiveCompare(name) == .orderedSame }
            let places = Set(named.map { $0.place?.path ?? $0.keptPicture ?? $0.id.uuidString })
            guard places.count < 2 else {
                unclear += 1
                continue
            }
            if let file = named.first, !taken.contains(where: { $0.id == file.id }) {
                taken.append(file)
            }
        }
        return (taken, unclear)
    }
}
