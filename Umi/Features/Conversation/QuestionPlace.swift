import Foundation

// A question and the chat it was asked in, fixed when it is asked: its answer lands there whatever chat is open.
nonisolated struct QuestionPlace: Hashable, Sendable {
    let chatID: UUID
    let messageID: ChatMessage.ID
}
