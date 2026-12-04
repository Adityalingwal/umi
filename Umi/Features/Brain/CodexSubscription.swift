import Foundation
import OSLog

final class CodexSubscription: Brain {
    private static let model = "gpt-6.2-astra"
    private static let effort = "low"
    private static let removedVariables: Set<String> = ["OPENAI_API_KEY", "CODEX_API_KEY", "CODEX_ACCESS_TOKEN"]

    private let executable: CodexExecutable
    private let folders: CodexFolders
    private let environment: [String: String]
    private let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Umi", category: "Brain")
    private let launcher: CodexLauncher
    private var connection: CodexConnection?
    private var connectionLogin: CodexLoginStamp?
    private var starting: Task<(CodexConnection, CodexLoginStamp), any Error>?
    private var ahead: Task<CodexThread, any Error>?
    private let keeper = CodexKeeper()
    // The newest answer, so the next question of its chat waits until that answer's turn has ended.
    private var latestAnswer: (chatID: UUID, task: Task<Void, Never>)?

    init(executable: CodexExecutable, folders: CodexFolders, environment: [String: String]) {
        self.executable = executable
        self.folders = folders
        self.environment = environment
        launcher = CodexLauncher(executable: executable, folders: folders, environment: environment, model: Self.model)
    }

    static func childEnvironment(from environment: [String: String], home: URL) -> [String: String] {
        var child = environment.filter { !removedVariables.contains($0.key) }
        child["CODEX_HOME"] = home.path
        return child
    }

    func prepare() {
        guard ahead == nil else { return }
        ahead = Task { [weak self] in
            guard let self else { throw CancellationError() }
            do {
                return try await startThread()
            } catch {
                let reason = (error as? BrainError).map { String(describing: $0) } ?? "unexpected"
                logger.error("Codex could not be started ahead: \(reason, privacy: .public)")
                throw error
            }
        }
    }

    func stop() {
        ahead?.cancel()
        ahead = nil
        starting?.cancel()
        starting = nil
        keeper.stop()
        connection?.stop()
        connection = nil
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
            var turn: CodexKeptThread?
            do {
                try Task.checkCancellation()
                var (thread, later) = try await threadToAnswer(question)
                turn = thread
                do {
                    try await relay(question, on: thread, later: later, into: continuation)
                } catch {
                    guard let reason = Self.reasonToTryAgain(error, onKeptThread: later != nil) else { throw error }
                    keeper.forget(thread, because: reason)
                    try Task.checkCancellation()
                    (thread, later) = try await threadToAnswer(question)
                    turn = thread
                    try await relay(question, on: thread, later: later, into: continuation)
                }
                continuation.finish()
                keeper.settle(thread)
            } catch is CancellationError {
                turn.map { keeper.forget($0, because: .afterFailureOrCancel) }
                continuation.finish(throwing: CancellationError())
            } catch let error as BrainError {
                turn.map { keeper.forget($0, because: .afterFailureOrCancel) }
                continuation.finish(throwing: error)
            } catch where Self.reasonToTryAgain(error, onKeptThread: true) != nil {
                logger.error("Codex gave no answer from a new thread either")
                turn.map { keeper.forget($0, because: .afterFailureOrCancel) }
                continuation.finish(throwing: BrainError.failed(.codex))
            } catch {
                logger.error("Codex failed unexpectedly: \(error.localizedDescription)")
                turn.map { keeper.forget($0, because: .afterFailureOrCancel) }
                continuation.finish(throwing: BrainError.failed(.codex))
            }
        }
        latestAnswer = (question.chatID, answering)
        continuation.onTermination = { _ in
            answering.cancel()
        }
        return stream
    }

    // Why a question is sent once more on a new thread: a kept thread Codex dropped before the turn began, or a thread
    // that gave no text and will give none (a first thread too).
    private static func reasonToTryAgain(_ error: any Error, onKeptThread isKept: Bool) -> KeptStartReason? {
        switch error {
        case let lost as CodexThreadLost: lost.reason
        case is CodexTurnNotStarted where isKept: .threadGone
        default: nil
        }
    }

    // The second call of a 3D model runs in a thread of its own on the same Codex, with the 3D prompt as its
    // instructions, so the chat's own thread and its conversation stay as they are. The thread lasts one answer.
    func makeModel(_ request: ModelRequest) -> AsyncThrowingStream<String, any Error> {
        let (stream, continuation) = AsyncThrowingStream.makeStream(of: String.self)
        let building = Task { [weak self] in
            guard let self else { return }
            do {
                guard executable.locate(environment: environment) != nil else {
                    stop()
                    throw BrainError.notInstalled(.codex)
                }
                let thread = try await startThread(instructions: ModelPrompt.page)
                defer { thread.connection.release(thread: thread.id) }
                try await CodexTurn(thread: thread, logger: logger).relay(
                    model: request,
                    effort: Self.effort,
                    into: continuation
                )
                continuation.finish()
            } catch is CancellationError {
                continuation.finish(throwing: CancellationError())
            } catch let error as BrainError {
                continuation.finish(throwing: error)
            } catch {
                logger.error("Codex failed unexpectedly: \(error.localizedDescription)")
                continuation.finish(throwing: BrainError.failed(.codex))
            }
        }
        continuation.onTermination = { _ in
            building.cancel()
        }
        return stream
    }

    private func relay(
        _ question: BrainQuestion,
        on thread: CodexKeptThread,
        later: KeptContext.Changes?,
        into continuation: AsyncThrowingStream<String, any Error>.Continuation
    ) async throws {
        thread.conversation.isAnswering = true
        defer { thread.conversation.isAnswering = false }
        try await CodexTurn(thread: thread.thread, logger: logger).relay(
            answerTo: question,
            later: later,
            effort: Self.effort,
            into: continuation
        )
    }

    // The kept thread when it can answer the question, with what its turn must carry (nil: everything, as a first
    // question does). Otherwise the thread started ahead, or a new one, becomes the kept thread.
    private func threadToAnswer(_ question: BrainQuestion) async throws -> (CodexKeptThread, KeptContext.Changes?) {
        guard executable.locate(environment: environment) != nil else {
            stop()
            throw BrainError.notInstalled(.codex)
        }
        let login = CodexLoginStamp(of: folders.userLogin)
        if let held = keeper.kept, held.thread.login != login {
            logger.notice("The Codex login file changed, so Codex starts again")
            keeper.forget(held, because: .loginChanged)
            stopConnection(held.thread.connection)
        }
        switch keeper.decide(question) {
        case let .keptThread(thread, later):
            return (thread, later)
        case let .newThread(reason):
            let thread = try await newThread()
            defer { prepare() }
            return (keeper.adopt(thread, for: question, because: reason), nil)
        }
    }

    // A warm Codex keeps the login it started with, so a changed login file means starting it again.
    private func newThread() async throws -> CodexThread {
        let thread = try await readyThread()
        let login = CodexLoginStamp(of: folders.userLogin)
        guard login != thread.login else { return thread }
        thread.connection.release(thread: thread.id)
        guard login != nil else { throw BrainError.notSignedIn(.codex) }
        logger.notice("The Codex login file changed, so Codex starts again")
        stopConnection(thread.connection)
        return try await startThread()
    }

    private func stopConnection(_ stopped: CodexConnection) {
        stopped.stop()
        if connection === stopped {
            connection = nil
        }
    }

    private func readyThread() async throws -> CodexThread {
        if let waiting = ahead {
            ahead = nil
            if let thread = try? await waiting.value, thread.connection.isRunning {
                return thread
            }
            logger.notice("No Codex thread was ready ahead, starting one now")
        }
        return try await startThread()
    }

    private func startThread(instructions: String = UmiPrompt.withWebLookups) async throws -> CodexThread {
        let (connection, login) = try await runningConnection()
        try await folders.prepare()
        let result = try await connection.request("thread/start", [
            "ephemeral": true,
            "baseInstructions": instructions,
            "sandbox": "read-only",
            "approvalPolicy": "never",
            "model": Self.model,
            "cwd": folders.work.path
        ])
        guard let threadID = (result["thread"] as? [String: Any])?["id"] as? String else {
            throw BrainError.failed(.codex)
        }
        let model = result["model"] as? String ?? Self.model
        return CodexThread(connection: connection, id: threadID, model: model, login: login)
    }

    private func runningConnection() async throws -> (CodexConnection, CodexLoginStamp) {
        if let connection, let connectionLogin, connection.isRunning {
            return (connection, connectionLogin)
        }
        if let starting {
            return try await starting.value
        }
        let start = Task { try await self.launcher.start() }
        starting = start
        defer { starting = nil }
        let (connection, login) = try await start.value
        self.connection = connection
        connectionLogin = login
        return (connection, login)
    }
}
