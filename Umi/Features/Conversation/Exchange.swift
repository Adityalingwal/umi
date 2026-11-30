import Foundation

nonisolated struct Exchange: Sendable {
    private static let mostForBrain = 20

    let question: String
    let answer: String
    let askedAt: Date

    // The last exchanges of one chat's messages, oldest first: a question right before its answer.
    static func latest(in messages: [ChatMessage]) -> [Exchange] {
        let pairs = messages.indices.dropFirst().compactMap { index -> Exchange? in
            let question = messages[index - 1]
            let answer = messages[index]
            guard question.author == .user, answer.isAnswer else { return nil }
            return Exchange(question: question.text, answer: answer.text, askedAt: question.time)
        }
        return Array(pairs.suffix(mostForBrain))
    }
}
