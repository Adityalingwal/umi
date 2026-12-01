import Foundation

// The files a question that came with none is asked with: those of the newest earlier question of its own chat that
// came with files and has an answer the user sees, or else the files its chat's note took along from an earlier chat.
// A question with files that got no answer leaves them as they were.
enum FollowUpFiles {
    static func files(before questionID: ChatMessage.ID, in messages: [ChatMessage]) -> [SentFile] {
        guard let question = messages.firstIndex(where: { $0.id == questionID }) else { return [] }
        return latest(in: Array(messages[..<question]))
    }

    // The files a next question after these messages would be asked with.
    static func latest(in messages: [ChatMessage]) -> [SentFile] {
        let asked = messages.indices.reversed().first { index in
            let message = messages[index]
            let isAnswered = message.author == .user && index + 1 < messages.endIndex && messages[index + 1].isAnswer
            return !message.files.isEmpty && (isAnswered || message.note != nil)
        }
        return asked.map { messages[$0].files } ?? []
    }
}

extension Conversation {
    // A later question in the chat reads these again from where they are; a pasted picture from its chat's folder.
    func followUpFiles(for question: QuestionPlace) -> [SentFile.Source] {
        shelf.followUpFiles(for: question)
    }
}
