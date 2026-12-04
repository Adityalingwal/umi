import Foundation

// The files a question that came with none is asked with: those of the newest earlier question of its own chat that
// came with files and has an answer the user sees, or else the files its chat's note took along from an earlier chat.
// A question with files that got no answer leaves them as they were.
enum FollowUpFiles {
    static func files(before questionID: ChatMessage.ID, in messages: [ChatMessage]) -> [SentFile] {
        message(before: questionID, in: messages)?.files ?? []
    }

    // The message that came with the files: a question, or the note's message.
    static func message(before questionID: ChatMessage.ID, in messages: [ChatMessage]) -> ChatMessage? {
        guard let question = messages.firstIndex(where: { $0.id == questionID }) else { return nil }
        return newest(in: Array(messages[..<question]))
    }

    // The files a next question after these messages would be asked with.
    static func latest(in messages: [ChatMessage]) -> [SentFile] {
        newest(in: messages)?.files ?? []
    }

    private static func newest(in messages: [ChatMessage]) -> ChatMessage? {
        let asked = messages.indices.reversed().first { index in
            let message = messages[index]
            let isAnswered = message.author == .user && index + 1 < messages.endIndex && messages[index + 1].isAnswer
            return !message.files.isEmpty && (isAnswered || message.note != nil)
        }
        return asked.map { messages[$0] }
    }
}
