import Foundation

// A hold's event with the chat current when the event came. At launch the turn takes holds only once the chats are
// read and the voice is ready, so each event is tagged as it comes, not when the turn takes it.
struct ChatHold {
    let event: HoldEvent
    let chatID: UUID

    static func tagging(
        _ holds: AsyncStream<HoldEvent>,
        by conversation: Conversation
    ) -> (holds: AsyncStream<ChatHold>, tagging: Task<Void, Never>) {
        let (tagged, continuation) = AsyncStream.makeStream(of: ChatHold.self)
        let tagging = Task { [weak conversation] in
            for await event in holds {
                guard let conversation else { break }
                continuation.yield(ChatHold(event: event, chatID: conversation.currentChatID))
            }
            continuation.finish()
        }
        return (tagged, tagging)
    }
}
