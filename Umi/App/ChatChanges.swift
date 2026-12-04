import Foundation

// The work that runs for a chat beside its answers: the 3D models being built and the background jobs.
struct ChatBackgroundWork {
    let builds: ModelBuilds
    let jobs: Jobs
}

// What deleting every chat or one chat, and opening another chat, do to the turn and the board.
enum ChatChanges {
    // Deleting every chat stops a running answer, and deleting one chat stops its own; opening another chat leaves it
    // running. Each chat keeps its own files, drawing and half-typed text, so an opening only hides the board; a
    // drawing still being drawn goes on for its own chat. Deleting a chat also deletes its jobs, and every change of
    // the chat in use is told to the turn's brain.
    static func follow(
        _ changes: (clears: AsyncStream<Void>, deletions: AsyncStream<UUID>),
        of conversation: Conversation,
        turn: Turn,
        board: Board,
        with background: ChatBackgroundWork
    ) async {
        await withDiscardingTaskGroup { group in
            group.addTask {
                for await _ in changes.clears {
                    await clearChat(turn: turn, board: board, conversation: conversation, background: background)
                    await turn.chatInUseChanged(to: conversation.currentChatID)
                }
            }
            group.addTask {
                for await chatID in changes.deletions {
                    await deleteChat(
                        chatID, turn: turn, board: board, conversation: conversation, background: background
                    )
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
    private static func clearChat(
        turn: Turn,
        board: Board,
        conversation: Conversation,
        background: ChatBackgroundWork
    ) async {
        background.builds.removeAll()
        turn.escape()
        turn.forgetFiles()
        board.forget()
        conversation.clear()
        await background.jobs.deleteAll()
    }

    // The same order for one chat: its builds and its running answer stop first. Its jobs go last: a working one is
    // stopped, then its folder and kept conversation are removed.
    private static func deleteChat(
        _ chatID: UUID,
        turn: Turn,
        board: Board,
        conversation: Conversation,
        background: ChatBackgroundWork
    ) async {
        background.builds.remove(inChat: chatID)
        turn.stopAnswer(inChat: chatID)
        board.forget(chat: chatID)
        conversation.delete(chatID)
        await background.jobs.delete(ofChat: chatID)
    }
}
