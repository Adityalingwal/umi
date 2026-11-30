// What Clear chat and opening another chat do to the turn and the board.
enum ChatChanges {
    // Clear chat stops a running answer; opening another chat leaves it running. Until each chat keeps its own files
    // and drawing, both forget them; a drawing still being drawn goes on for its own chat.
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
                    await forgetLeftChat(turn: turn, board: board)
                }
            }
        }
    }

    // A running answer goes on in its own chat, its drawing too, out of sight; with none running, the drawing goes.
    private static func forgetLeftChat(turn: Turn, board: Board) {
        turn.forgetFiles()
        guard !turn.isAnswering else {
            board.chatOpenedWhileAnswering()
            return
        }
        board.forget()
    }

    // A running answer stops exactly as Esc stops it, and first, so nothing it writes later finds its question.
    private static func clearChat(turn: Turn, board: Board, conversation: Conversation) {
        turn.escape()
        turn.forgetFiles()
        board.forget()
        conversation.clear()
    }
}
