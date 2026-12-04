import Foundation
import OSLog

final class ClaudeSubscription: Brain {
    nonisolated static let model = "claude-fable-5-2"
    nonisolated static let effort = "low"

    private let executable: ClaudeExecutable
    private let environment: [String: String]
    private let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Umi", category: "Brain")
    private var spare: ClaudeProcess?
    private let keeper = ClaudeKeeper()
    // The newest answer, so the next question of its chat waits until that answer's process is ready for it.
    private var latestAnswer: (chatID: UUID, task: Task<Void, Never>)?

    init(executable: ClaudeExecutable, environment: [String: String]) {
        self.executable = executable
        self.environment = environment
    }

    private static let removedVariables: Set<String> = ["ANTHROPIC_API_KEY", "ANTHROPIC_BASE_URL"]

    static func childEnvironment(from environment: [String: String]) -> [String: String] {
        environment.filter { !removedVariables.contains($0.key) }
    }

    func prepare() {
        do {
            spare = try startProcess(arguments: Self.arguments)
        } catch {
            logger.error("Claude could not be started ahead: \(String(describing: error), privacy: .public)")
        }
    }

    func prepareIfNeeded() {
        guard spare?.isRunning != true else { return }
        prepare()
    }

    func stop() {
        spare?.stop()
        spare = nil
        keeper.stop()
    }

    func chatInUseChanged(to chatID: UUID) {
        keeper.chatInUseChanged(to: chatID)
    }

    func answerStoppedByUser() {
        keeper.answerStoppedByUser()
    }

    func brainSwitched() {
        keeper.brainSwitched()
    }

    func answer(_ question: BrainQuestion) -> AsyncThrowingStream<String, any Error> {
        let (stream, continuation) = AsyncThrowingStream.makeStream(of: String.self)
        let before = latestAnswer?.chatID == question.chatID ? latestAnswer?.task : nil
        let answering = Task { [weak self] in
            await before?.value
            guard let self else { return }
            var turn: ClaudeKeptProcess?
            do {
                try Task.checkCancellation()
                let (process, later) = try processToAnswer(question)
                turn = process
                process.isAnswering = true
                defer { process.isAnswering = false }
                let ending = try await process.process.stoppingOnCancel {
                    try await relay(process.process.ask(question, later: later), into: continuation)
                }
                continuation.finish()
                await keeper.settle(process, after: ending)
            } catch is CancellationError {
                logger.notice("Claude was stopped before its answer ended")
                turn.map { keeper.forget($0, because: .afterFailureOrCancel) }
                continuation.finish(throwing: CancellationError())
            } catch {
                turn.map { keeper.forget($0, because: .afterFailureOrCancel) }
                continuation.finish(throwing: error)
            }
        }
        latestAnswer = (question.chatID, answering)
        continuation.onTermination = { reason in
            if case .cancelled = reason {
                answering.cancel()
            }
        }
        return stream
    }

    // The second call of a 3D model runs in a process of its own, with the 3D prompt as its instructions and no tools,
    // so the kept one and its web tools stay as they are. It lasts one answer.
    func makeModel(_ request: ModelRequest) -> AsyncThrowingStream<String, any Error> {
        let (stream, continuation) = AsyncThrowingStream.makeStream(of: String.self)
        let building = Task { [weak self] in
            guard let self else { return }
            do {
                let process = try startProcess(arguments: Self.modelArguments)
                defer { process.stop() }
                _ = try await process.stoppingOnCancel {
                    try await relay(process.ask(request), into: continuation)
                }
                continuation.finish()
            } catch is CancellationError {
                logger.notice("Claude was stopped before the 3D model's page ended")
                continuation.finish(throwing: CancellationError())
            } catch {
                continuation.finish(throwing: error)
            }
        }
        continuation.onTermination = { _ in
            building.cancel()
        }
        return stream
    }

    @discardableResult
    private func relay(
        _ lines: AsyncStream<String>,
        into continuation: AsyncThrowingStream<String, any Error>.Continuation
    ) async throws -> ClaudeTurnEnding {
        var failure: BrainError?
        var hasText = false
        var gap = LookupGap()
        for await line in lines {
            try Task.checkCancellation()
            let event = ClaudeStreamEvent(line: line)
            switch event {
            case .started, .toolStarted:
                note(event, gap: &gap)
            case .text(let piece):
                hasText = true
                gap.pieces(for: piece).forEach { continuation.yield($0) }
            case .messageEnded where hasText:
                logger.notice("Claude's answer text ended")
                return .textEnded
            case .apiError(let error):
                logger.error("Claude reported an error: \(String(describing: error), privacy: .public)")
                failure = error
            case .connectionLost:
                logger.error("Claude could not reach its server, stopping without retries")
                throw BrainError.noInternet
            case let .finished(cacheRead, cacheCreated):
                if let failure {
                    throw failure
                }
                return .resultCame(cacheRead: cacheRead, cacheCreated: cacheCreated)
            case .failed:
                throw failure ?? .failed(.claude)
            case .messageEnded, .other:
                continue
            }
        }
        try Task.checkCancellation()
        throw BrainError.answerEndedEarly(.claude)
    }

    private func note(_ event: ClaudeStreamEvent, gap: inout LookupGap) {
        switch event {
        case let .started(apiKeySource, model, tools):
            logger.notice("Claude stream started, model \(model, privacy: .public)")
            logger.notice("Claude key source: \(apiKeySource, privacy: .public)")
            logger.notice("Claude's tools: \(Self.loggedNames(tools), privacy: .public)")
        case .toolStarted(let name):
            logger.notice("Claude called \(Self.loggedNames([name]), privacy: .public)")
            gap.toolStarted()
        default:
            break
        }
    }

    // A spare keeps running after Claude Code is uninstalled, so a missing executable stops it and the kept process.
    private func processToAnswer(
        _ question: BrainQuestion
    ) throws -> (process: ClaudeKeptProcess, later: KeptContext.Changes?) {
        guard executable.locate(environment: environment) != nil else {
            spare?.stop()
            spare = nil
            keeper.stop()
            throw BrainError.notInstalled(.claude)
        }
        return try keeper.processToAnswer(question) { [self] in
            defer { prepare() }
            guard let ready = spare, ready.isRunning else { return try startProcess(arguments: Self.arguments) }
            spare = nil
            return ready
        }
    }

    private func startProcess(arguments: [String]) throws -> ClaudeProcess {
        guard let executableURL = executable.locate(environment: environment) else {
            throw BrainError.notInstalled(.claude)
        }
        let process = ClaudeProcess(
            executableURL: executableURL,
            arguments: arguments,
            environment: Self.childEnvironment(from: environment)
        )
        do {
            try process.start()
        } catch {
            logger.error("Claude did not start: \(error.localizedDescription)")
            throw BrainError.didNotStart(.claude)
        }
        return process
    }

    // A tool name comes from Claude's process, so only the names Umi gave it are written as they are.
    private static func loggedNames(_ names: [String]) -> String {
        names.map { tools.contains($0) ? $0 : "other" }.joined(separator: ", ")
    }

    // Web search and page reading only: no tool that runs a command or reads or writes a file.
    static let tools = ["WebSearch", "WebFetch"]

    // The 3D model call: the same model and effort, its own instructions, and no tool at all.
    static let modelArguments = [
        "-p",
        "--input-format", "stream-json",
        "--output-format", "stream-json",
        "--verbose",
        "--include-partial-messages",
        "--model", model,
        "--effort", effort,
        "--system-prompt", ModelPrompt.page,
        "--tools", "",
        "--permission-prompts", "none",
        "--setting-sources", "",
        "--strict-mcp-config",
        "--no-session-persistence"
    ]

    static let arguments = [
        "-p",
        "--input-format", "stream-json",
        "--output-format", "stream-json",
        "--verbose",
        "--include-partial-messages",
        "--model", model,
        "--effort", effort,
        "--system-prompt", UmiPrompt.withWebLookups,
        "--tools", tools.joined(separator: ","),
        "--allowedTools", tools.joined(separator: ","),
        "--permission-prompts", "none",
        "--setting-sources", "",
        "--strict-mcp-config",
        "--no-session-persistence"
    ]
}
