import Foundation
import OSLog

final class ClaudeBrain: Brain {
    private let subscription: ClaudeSubscription
    // Nil only when the Debug launch argument -UmiNoClaudeKey sets the key aside.
    private let api: ClaudeAPI?
    private let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Umi", category: "Brain")
    private var answering: Task<Void, Never>?

    init(subscription: ClaudeSubscription, api: ClaudeAPI?) {
        self.subscription = subscription
        self.api = api
    }

    func prepareIfNeeded() {
        subscription.prepareIfNeeded()
    }

    func chatInUseChanged(to chatID: UUID) {
        subscription.chatInUseChanged(to: chatID)
    }

    func answerStoppedByUser() {
        subscription.answerStoppedByUser()
    }

    func brainSwitched() {
        subscription.brainSwitched()
    }

    func stop() {
        answering?.cancel()
        answering = nil
        subscription.stop()
    }

    func answer(_ question: BrainQuestion) -> AsyncThrowingStream<String, any Error> {
        let (stream, continuation) = AsyncThrowingStream.makeStream(of: String.self)
        let relay = ClaudeRelay(continuation: continuation)
        let task = Task { [weak self] in
            do {
                guard let self else { throw CancellationError() }
                try await answer(question, through: relay)
                continuation.finish()
            } catch is CancellationError {
                continuation.finish(throwing: CancellationError())
            } catch {
                continuation.finish(throwing: error)
            }
        }
        answering = task
        continuation.onTermination = { _ in
            task.cancel()
        }
        return stream
    }

    // The second call of a 3D model goes the way a question does: over the API with a key, else the CLI.
    func makeModel(_ request: ModelRequest) -> AsyncThrowingStream<String, any Error> {
        let (stream, continuation) = AsyncThrowingStream.makeStream(of: String.self)
        let relay = ClaudeRelay(continuation: continuation)
        let task = Task { [weak self] in
            do {
                guard let self else { throw CancellationError() }
                try await makeModel(request, through: relay)
                continuation.finish()
            } catch is CancellationError {
                continuation.finish(throwing: CancellationError())
            } catch {
                continuation.finish(throwing: error)
            }
        }
        continuation.onTermination = { _ in
            task.cancel()
        }
        return stream
    }

    private func makeModel(_ request: ModelRequest, through relay: ClaudeRelay) async throws {
        if let (api, key) = await apiWithKey() {
            try Task.checkCancellation()
            logger.notice("Claude makes the 3D model over the API")
            relay.road = .api
            do {
                try await api.makeModel(request, key: key, giving: relay.give)
                return
            } catch let problem as ClaudeAPIProblem {
                logger.notice("Claude falls back to the CLI: \(problem.reason, privacy: .public)")
            }
        }
        try Task.checkCancellation()
        logger.notice("Claude makes the 3D model over the CLI")
        relay.road = .cli
        for try await piece in subscription.makeModel(request) {
            relay.give(piece)
        }
        try Task.checkCancellation()
    }

    private func answer(_ question: BrainQuestion, through relay: ClaudeRelay) async throws {
        let apiWithKey = await apiWithKey()
        try Task.checkCancellation()
        if let (api, key) = apiWithKey {
            logger.notice("Claude answers over the API")
            relay.road = .api
            do {
                try await api.answer(question, key: key, giving: relay.give)
                return
            } catch let problem as ClaudeAPIProblem {
                logger.notice("Claude falls back to the CLI: \(problem.reason, privacy: .public)")
            }
            try Task.checkCancellation()
        }
        relay.road = .cli
        for try await piece in subscription.answer(question) {
            relay.give(piece)
        }
        try Task.checkCancellation()
    }

    private func apiWithKey() async -> (ClaudeAPI, ClaudeAPIKey)? {
        guard let api else {
            logger.notice("Claude answers over the CLI: the API key is set aside for this launch")
            return nil
        }
        guard let key = await api.key() else {
            logger.notice("Claude answers over the CLI: the build holds no API key")
            return nil
        }
        return (api, key)
    }
}
