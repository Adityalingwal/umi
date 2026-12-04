import OSLog

struct CodexTurn {
    private static let answerItemTypes: Set<String> = ["userMessage", "agentMessage", "reasoning"]

    let thread: CodexThread
    let logger: Logger

    func relay(
        answerTo question: BrainQuestion,
        later changes: KeptContext.Changes?,
        effort: String,
        into continuation: AsyncThrowingStream<String, any Error>.Continuation
    ) async throws {
        let threadID = thread.id
        try await relay(into: continuation) { id in
            try await CodexTurnRequest.line(
                id: id, threadID: threadID, effort: effort, question: question, later: changes
            )
        }
    }

    func relay(
        model request: ModelRequest,
        effort: String,
        into continuation: AsyncThrowingStream<String, any Error>.Continuation
    ) async throws {
        let threadID = thread.id
        try await relay(into: continuation) { id in
            try CodexTurnRequest.line(id: id, threadID: threadID, effort: effort, model: request)
        }
    }

    private func relay(
        into continuation: AsyncThrowingStream<String, any Error>.Continuation,
        line makeLine: (Int) async throws -> Data
    ) async throws {
        let connection = thread.connection
        try await CodexGate.checkSignIn(connection)
        try Task.checkCancellation()
        let events = connection.events(forThread: thread.id)
        defer { connection.stopListening(thread: thread.id) }
        let id = connection.nextRequestID()
        let line = try await makeLine(id)
        try Task.checkCancellation()
        let threadID = thread.id
        let watch = CodexStartWatch {
            connection.giveUpWaiting(forReply: id, because: CodexThreadLost(reason: .threadStalled))
            connection.stopListening(thread: threadID)
        }
        defer { watch.settle() }
        let started: [String: Any]
        do {
            started = try await connection.send(line, awaiting: id)
        } catch let lost as CodexThreadLost {
            logger.error("Codex gave no reply to the turn on thread \(thread.shortID, privacy: .public)")
            throw lost
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            logger.notice("Codex did not start the turn on thread \(thread.shortID, privacy: .public)")
            throw CodexTurnNotStarted()
        }
        logger.notice(
            """
            Codex turn started on thread \(thread.shortID, privacy: .public), \
            service tier \(CodexTurnRequest.serviceTier, privacy: .public)
            """
        )
        guard let turnID = (started["turn"] as? [String: Any])?["id"] as? String else {
            throw BrainError.failed(.codex)
        }
        do {
            try await follow(events, turnID: turnID, watch: watch, into: continuation)
        } catch is CancellationError {
            interrupt(turnID)
            throw CancellationError()
        }
    }

    private func follow(
        _ events: AsyncStream<CodexEvent>,
        turnID: String,
        watch: CodexStartWatch,
        into continuation: AsyncThrowingStream<String, any Error>.Continuation
    ) async throws {
        var pieces = 0
        var failure: BrainError?
        var items: [String: Int] = [:]
        var gap = LookupGap()
        var usage: (input: Int, cached: Int)?
        for await event in events {
            try Task.checkCancellation()
            guard event.concerns(turnID) else { continue }
            watch.settle()
            switch event {
            case .text(_, let piece):
                pieces += 1
                gap.pieces(for: piece).forEach { continuation.yield($0) }
            case .itemStarted(_, let type):
                items[type, default: 0] += 1
                if !Self.answerItemTypes.contains(type) {
                    gap.toolStarted()
                }
            case let .error(_, error, willRetry):
                failure = try failureAfter(error, willRetry: willRetry, turnID: turnID) ?? failure
            case let .usage(_, input, cached):
                usage = (input, cached)
            case .threadClosed:
                throw threadClosed(pieces: pieces)
            case let .turnEnded(_, status, error):
                log(items, pieces: pieces, usage: usage)
                return try finish(status: status, error: error ?? failure, hasText: pieces > 0)
            case .turnNotice, .other:
                continue
            }
        }
        try Task.checkCancellation()
        throw endOfEvents(turnID: turnID, pieces: pieces, watch: watch)
    }

    // The events stopped without the turn's end: Umi gave up on a silent start, or the connection ended.
    private func endOfEvents(turnID: String, pieces: Int, watch: CodexStartWatch) -> any Error {
        guard pieces == 0 else { return BrainError.answerEndedEarly(.codex) }
        if watch.hasFired {
            logger.error("Codex gave no event for the turn on thread \(thread.shortID, privacy: .public)")
            interrupt(turnID)
            return CodexThreadLost(reason: .threadStalled)
        }
        logger.error("Codex's connection ended before thread \(thread.shortID, privacy: .public) gave any text")
        return CodexThreadLost(reason: .connectionEnded)
    }

    // An error that Codex will retry changes nothing, unless it is the loss of the connection: then the turn stops.
    private func failureAfter(_ error: BrainError, willRetry: Bool, turnID: String) throws -> BrainError? {
        guard willRetry else { return error }
        if error == .noInternet {
            logger.error("Codex could not reach its server, stopping without retries")
            interrupt(turnID)
            throw error
        }
        return nil
    }

    // A thread Codex let go before any text came was never told this question.
    private func threadClosed(pieces: Int) -> any Error {
        logger.error("Codex closed thread \(thread.shortID, privacy: .public)")
        return pieces == 0 ? CodexTurnNotStarted() : BrainError.answerEndedEarly(.codex)
    }

    private func finish(status: String, error: BrainError?, hasText: Bool) throws {
        switch status {
        case "completed" where hasText:
            return
        case "completed":
            throw BrainError.answerEndedEarly(.codex)
        default:
            logger.error("Codex's turn ended as \(status, privacy: .public)")
            throw error ?? .failed(.codex)
        }
    }

    private func interrupt(_ turnID: String) {
        do {
            try thread.connection.fire("turn/interrupt", ["threadId": thread.id, "turnId": turnID])
            logger.notice("Asked Codex to interrupt its turn")
        } catch {
            logger.error("Codex's turn could not be interrupted: \(error.localizedDescription)")
        }
    }

    private func log(_ items: [String: Int], pieces: Int, usage: (input: Int, cached: Int)?) {
        let cached = usage.map { "cached \($0.cached) of \($0.input) input tokens" } ?? "cached tokens not reported"
        logger.notice("Codex's turn on thread \(thread.shortID, privacy: .public): \(cached, privacy: .public)")
        let counts = items.sorted { $0.key < $1.key }.map { "\($0.key) \($0.value)" }
        let toolItems = items.filter { !Self.answerItemTypes.contains($0.key) }.values.reduce(0, +)
        let summary = (counts + ["tool items \(toolItems)", "text pieces \(pieces)"]).joined(separator: ", ")
        logger.notice("Codex answered with model \(thread.model, privacy: .public): \(summary, privacy: .public)")
    }
}
