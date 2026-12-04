import Foundation

// What deleting every chat or one chat, and opening another chat, do to the turn and the board.
enum ChatChanges {
    // Deleting every chat stops a running answer, and deleting one chat stops its own; opening another chat leaves it
    // running. Each chat keeps its own files, drawing and half-typed text, so an opening only hides the board; a
    // drawing still being drawn goes on for its own chat. Every change of the chat in use is told to the turn's brain.
    static func follow(
        _ changes: (clears: AsyncStream<Void>, deletions: AsyncStream<UUID>),
        of conversation: Conversation,
        turn: Turn,
        board: Board,
        builds: ModelBuilds
    ) async {
        await withDiscardingTaskGroup { group in
            group.addTask {
                for await _ in changes.clears {
                    await clearChat(turn: turn, board: board, conversation: conversation, builds: builds)
                    await turn.chatInUseChanged(to: conversation.currentChatID)
                }
            }
            group.addTask {
                for await chatID in changes.deletions {
                    await deleteChat(chatID, turn: turn, board: board, conversation: conversation, builds: builds)
                }
            }
            group.addTask {
                for await _ in conversation.chatOpenings {
                    await board.chatOpened()
                    await turn.chatInUseChanged(to: conversation.currentChatID)
                }
            }
        }
    }

    // The builds go first, so none says it is ready; a running answer stops exactly as Esc stops it, and first, so
    // nothing it writes later finds its question.
    private static func clearChat(turn: Turn, board: Board, conversation: Conversation, builds: ModelBuilds) {
        builds.removeAll()
        turn.escape()
        turn.forgetFiles()
        board.forget()
        conversation.clear()
    }

    // The same order for one chat: its builds and its running answer stop first.
    private static func deleteChat(
        _ chatID: UUID,
        turn: Turn,
        board: Board,
        conversation: Conversation,
        builds: ModelBuilds
    ) {
        builds.remove(inChat: chatID)
        turn.stopAnswer(inChat: chatID)
        board.forget(chat: chatID)
        conversation.delete(chatID)
    }
}
