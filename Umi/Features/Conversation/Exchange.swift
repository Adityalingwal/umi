import Foundation

nonisolated struct Exchange: Sendable {
    let question: String
    let answer: String
    let askedAt: Date
}
