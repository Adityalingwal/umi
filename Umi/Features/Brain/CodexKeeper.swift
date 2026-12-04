import Foundation
import OSLog

// The one thread that answers the chat in use: which it is, when it is used again and when it ends. A thread is told a
// question only after its last turn ended, and a thread that was let go is never told anything again.
final class CodexKeeper {
    enum Decision {
        // What the question must carry on top of what the thread already holds.
        case keptThread(CodexKeptThread, later: KeptContext.Changes)
        case newThread(because: KeptStartReason)
    }

    private(set) var kept: CodexKeptThread?
    // Why the next question starts a thread when none is kept.
    private var startReason = KeptStartReason.firstInChat
    private var chatInUse: UUID?
    // The brain was switched while the kept thread was still answering.
    private var leavesWhenSettled = false
    private let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Umi", category: "Brain")

    // The kept thread when it can answer the question. Otherwise a new thread is to answer it, given the chat's
    // exchanges as text; a kept thread still answering in another chat is left to end its answer.
    func decide(_ question: BrainQuestion) -> Decision {
        var why = startReason
        if let current = kept {
            guard let reason = current.reasonNotToAnswer(question) else {
                current.conversation.continues(with: question)
                let id = current.thread.shortID
                logger.notice("Codex answers with the kept thread \(id, privacy: .public)")
                return .keptThread(current, later: current.conversation.context.take(from: question))
            }
            why = reason
            if !current.conversation.isAnswering {
                forget(current, because: reason)
            }
        }
        return .newThread(because: why)
    }

    // The thread becomes the kept one, and the question is given everything a first question holds.
    func adopt(_ thread: CodexThread, for question: BrainQuestion, because reason: KeptStartReason) -> CodexKeptThread {
        let new = CodexKeptThread(thread: thread, for: question)
        _ = new.conversation.context.take(from: question)
        kept = new
        leavesWhenSettled = false
        startReason = .firstInChat
        let (id, reasonText) = (thread.shortID, reason.rawValue)
        logger.notice("Codex answers with a new thread \(id, privacy: .public): \(reasonText, privacy: .public)")
        return new
    }

    // A turn ended normally; the thread stays kept unless it must not be told another question.
    func settle(_ answered: CodexKeptThread) {
        guard kept === answered else {
            release(answered)
            return
        }
        if answered.conversation.lastTurnCarriedDocument {
            forget(answered, because: .afterDocumentTurn)
            return
        }
        if leavesWhenSettled {
            forget(answered, because: .brainSwitched)
            return
        }
        if let chatInUse, chatInUse != answered.conversation.chatID {
            forget(answered, because: .otherChat)
        }
    }

    // The brain was switched: a new thread starts the next time Codex is picked, once any answer the kept one is
    // giving has ended.
    func brainSwitched() {
        guard let kept else { return }
        if kept.conversation.isAnswering {
            leavesWhenSettled = true
        } else {
            forget(kept, because: .brainSwitched)
        }
    }

    // The chat in use changed: the kept thread of another chat ends once any answer it is giving has ended.
    func chatInUseChanged(to chatID: UUID) {
        chatInUse = chatID
        guard let kept, kept.conversation.chatID != chatID, !kept.conversation.isAnswering else { return }
        forget(kept, because: .otherChat)
    }

    // Esc: the thread is not kept any more, but a turn still running is left to its answer's own cancel, which asks
    // Codex to interrupt it and then lets the thread go.
    func answerStoppedByUser() {
        guard let kept, kept.conversation.isAnswering else { return }
        self.kept = nil
        startReason = .afterFailureOrCancel
    }

    // The thread is let go now and is not kept; the next question starts another for the reason given.
    func forget(_ forgotten: CodexKeptThread, because reason: KeptStartReason) {
        release(forgotten)
        guard kept === forgotten else { return }
        kept = nil
        startReason = reason
    }

    func stop() {
        kept = nil
    }

    private func release(_ thread: CodexKeptThread) {
        thread.thread.connection.release(thread: thread.thread.id)
    }
}
