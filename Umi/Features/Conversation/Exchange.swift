import Foundation

nonisolated struct Exchange: Sendable {
    let question: String
    let answer: String
    let askedAt: Date

    // Every finished exchange of one chat's messages, oldest first: a question right before its answer.
    static func all(in messages: [ChatMessage]) -> [Exchange] {
        messages.indices.dropFirst().compactMap { index -> Exchange? in
            let question = messages[index - 1]
            let answer = messages[index]
            guard question.author == .user, answer.isAnswer else { return nil }
            return Exchange(question: question.text, answer: answer.text, askedAt: question.time)
        }
    }
}
