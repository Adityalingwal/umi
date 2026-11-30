// What Clear chat and opening another chat do to the turn and the board.
enum ChatChanges {
    // Clear chat stops a running answer; opening another chat leaves it running. Each chat keeps its own files,
    // drawing and half-typed text, so an opening only hides the board; a drawing still being drawn goes on for its own
    // chat.
    static func follow(
        _ chatClears: AsyncStream<Void>,
        of conversation: Conversation,
        turn: Turn,
        board: Board
    ) async {
        await withDiscardingTaskGroup { group in
            group.addTask {
                for await _ in chatClears {
                    await clearChat(turn: turn, board: board, conversation: conversation)
                }
            }
            group.addTask {
                for await _ in conversation.chatOpenings {
                    await board.chatOpened()
                }
            }
        }
    }

    // A running answer stops exactly as Esc stops it, and first, so nothing it writes later finds its question.
    private static func clearChat(turn: Turn, board: Board, conversation: Conversation) {
        turn.escape()
        turn.forgetFiles()
        board.forget()
        conversation.clear()
    }
}
