import Foundation
import OSLog

// The one process that answers the chat in use: which it is, when it is used again and when it ends. A process that
// is told a question is told nothing else until that turn's result was read.
final class ClaudeKeeper {
    private static let resultWait = Duration.seconds(10)

    private(set) var kept: ClaudeKeptProcess?
    // Why the next question starts a process when none is kept.
    private var startReason = KeptStartReason.firstInChat
    private var chatInUse: UUID?
    // The brain was switched while the kept process was still answering.
    private var leavesWhenSettled = false
    private let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Umi", category: "Brain")

    // The kept process when it can answer the question, with what its message must carry (nil: everything, as a first
    // message does). Otherwise the process `start` gives becomes the kept one, and the question is given the chat's
    // exchanges as text. A kept process still answering in another chat is left to end its answer.
    func processToAnswer(
        _ question: BrainQuestion,
        start: () throws -> ClaudeProcess
    ) throws -> (process: ClaudeKeptProcess, later: KeptContext.Changes?) {
        var why = startReason
        if let current = kept {
            guard let reason = current.reasonNotToAnswer(question) else {
                current.continues(with: question)
                logger.notice("Claude answers with the kept process")
                return (current, current.context.take(from: question))
            }
            why = reason
            if !current.isAnswering {
                forget(current, because: reason)
            }
        }
        let process = try start()
        let new = ClaudeKeptProcess(process: process, for: question)
        kept = new
        leavesWhenSettled = false
        startReason = .firstInChat
        let (pid, reasonText) = (process.processID, why.rawValue)
        logger.notice(
            "Claude answers with a new process, pid \(pid, privacy: .public): \(reasonText, privacy: .public)"
        )
        _ = new.context.take(from: question)
        return (new, nil)
    }

    // The process is ready for the next question only once its turn's result was read, so that is read before the
    // answer's task ends; when no result comes in time, or the turn ends in a failure, the process is forgotten.
    func settle(_ answered: ClaudeKeptProcess, after ending: ClaudeTurnEnding) async {
        let cache: (read: Int?, created: Int?)
        switch ending {
        case let .resultCame(read, created):
            cache = (read, created)
        case .textEnded:
            guard let result = await readResult(of: answered.process) else {
                logger.error("Claude's turn did not end with its result, so its process is not kept")
                forget(answered, because: .afterFailureOrCancel)
                return
            }
            cache = result
        }
        let (read, created) = (Self.tokens(cache.read), Self.tokens(cache.created))
        logger.notice(
            "Claude's turn cached tokens: read \(read, privacy: .public), created \(created, privacy: .public)"
        )
        guard kept === answered else {
            answered.process.stop()
            return
        }
        if answered.lastTurnCarriedDocument {
            forget(answered, because: .afterDocumentTurn)
            return
        }
        if leavesWhenSettled {
            forget(answered, because: .brainSwitched)
            return
        }
        if let chatInUse, chatInUse != answered.chatID {
            forget(answered, because: .otherChat)
        }
    }

    // The brain was switched: a new process starts the next time Claude is picked, once any answer the kept one is
    // giving has ended.
    func brainSwitched() {
        guard let kept else { return }
        if kept.isAnswering {
            leavesWhenSettled = true
        } else {
            forget(kept, because: .brainSwitched)
        }
    }

    // The chat in use changed: the kept process of another chat ends once any answer it is giving has ended.
    func chatInUseChanged(to chatID: UUID) {
        chatInUse = chatID
        guard let kept, kept.chatID != chatID, !kept.isAnswering else { return }
        forget(kept, because: .otherChat)
    }

    // Esc after the answer's text ended leaves nothing to cancel in the answer's stream, so a turn still being read to
    // its result is stopped and forgotten here.
    func answerStoppedByUser() {
        guard let kept, kept.isAnswering else { return }
        forget(kept, because: .afterFailureOrCancel)
    }

    // The process stops now and is not kept; the next question starts another for the reason given.
    func forget(_ forgotten: ClaudeKeptProcess, because reason: KeptStartReason) {
        forgotten.process.stop()
        guard kept === forgotten else { return }
        kept = nil
        startReason = reason
    }

    func stop() {
        kept?.process.stop()
        kept = nil
    }

    // The rest of a turn whose text has ended, read to its result from the process's one reader. Nil when the turn ends
    // without one.
    private func readResult(of process: ClaudeProcess) async -> (read: Int?, created: Int?)? {
        let watchdog = Task {
            try await Task.sleep(for: Self.resultWait)
            process.stop()
        }
        defer { watchdog.cancel() }
        for await line in process.lines {
            switch ClaudeStreamEvent(line: line) {
            case let .finished(read, created): return (read, created)
            case .failed, .connectionLost, .apiError: return nil
            default: continue
            }
        }
        return nil
    }

    private static func tokens(_ count: Int?) -> String {
        count.map(String.init) ?? "not reported"
    }
}
