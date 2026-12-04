import Foundation

nonisolated struct Exchange: Sendable {
    let question: String
    let answer: String
    let askedAt: Date

    // Every finished exchange of one chat's messages, oldest first: a question right before its answer.
    static func all(in messages: [ChatMessage]) -> [Exchange] {
        pairs(in: messages).map { pair in
            Exchange(question: pair.question.text, answer: pair.answer.text, askedAt: pair.question.time)
        }
    }

    // Where the exchange a question started stands in `all(in:)`; nil while the question has no answer.
    static func position(ofQuestion questionID: ChatMessage.ID, in messages: [ChatMessage]) -> Int? {
        pairs(in: messages).firstIndex { $0.question.id == questionID }
    }

    private static func pairs(in messages: [ChatMessage]) -> [(question: ChatMessage, answer: ChatMessage)] {
        messages.indices.dropFirst().compactMap { index in
            let question = messages[index - 1]
            let answer = messages[index]
            guard question.author == .user, answer.isAnswer else { return nil }
            return (question, answer)
        }
    }
}
