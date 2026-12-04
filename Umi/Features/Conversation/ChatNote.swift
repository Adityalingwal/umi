import Foundation

// The note a chat started from: what the brain wrote from the earlier chat for this one, shown at the top of the new
// chat as a card and given to the brain with the questions asked there, once to a kept conversation. Its files are
// those of the message it is attached to.
nonisolated struct ChatNote: Identifiable, Equatable, Sendable {
    let id: UUID
    let text: String
}
