import Foundation

// The files a question that came with none is asked with: those of the newest earlier question of its own chat that
// came with files and has an answer the user sees. A question with files that got no answer leaves them as they were.
enum FollowUpFiles {
    static func files(before questionID: ChatMessage.ID, in messages: [ChatMessage]) -> [SentFile] {
        guard let question = messages.firstIndex(where: { $0.id == questionID }) else { return [] }
        let asked = messages[..<question].indices.reversed().first { index in
            let message = messages[index]
            return message.author == .user && !message.files.isEmpty
                && index + 1 < messages.endIndex && messages[index + 1].isAnswer
        }
        return asked.map { messages[$0].files } ?? []
    }
}
