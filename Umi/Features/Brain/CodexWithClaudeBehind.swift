import Foundation
import OSLog

// Codex answers; when its stream ends with an error before it gave a piece, Claude answers the same call instead.
struct CodexWithClaudeBehind: Brain {
    let codex: CodexSubscription
    let claude: ClaudeBrain
    private let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Umi", category: "Brain")

    init(codex: CodexSubscription, claude: ClaudeBrain) {
        self.codex = codex
        self.claude = claude
    }

    func answer(_ question: BrainQuestion) -> AsyncThrowingStream<String, any Error> {
        stream(first: codex.answer(question), then: { claude.answer(question) })
    }

    func makeModel(_ request: ModelRequest) -> AsyncThrowingStream<String, any Error> {
        stream(first: codex.makeModel(request), then: { claude.makeModel(request) })
    }

    private func stream(
        first: AsyncThrowingStream<String, any Error>,
        then fallback: @escaping () -> AsyncThrowingStream<String, any Error>
    ) -> AsyncThrowingStream<String, any Error> {
        let (stream, continuation) = AsyncThrowingStream.makeStream(of: String.self)
        let logger = logger
        let task = Task {
            var hasGivenPiece = false
            do {
                for try await piece in first {
                    hasGivenPiece = true
                    continuation.yield(piece)
                }
                continuation.finish()
            } catch where Self.isCancel(error) {
                continuation.finish(throwing: CancellationError())
            } catch where !hasGivenPiece {
                let reason = Self.kind(of: error)
                logger.notice("Codex failed before its answer began (\(reason, privacy: .public)), so Claude answers")
                await Self.relay(fallback(), into: continuation, orFailWith: error, logger: logger)
            } catch {
                continuation.finish(throwing: error)
            }
        }
        continuation.onTermination = { _ in
            task.cancel()
        }
        return stream
    }

    private static func relay(
        _ claudeStream: AsyncThrowingStream<String, any Error>,
        into continuation: AsyncThrowingStream<String, any Error>.Continuation,
        orFailWith codexError: any Error,
        logger: Logger
    ) async {
        var hasGivenPiece = false
        do {
            for try await piece in claudeStream {
                hasGivenPiece = true
                continuation.yield(piece)
            }
            continuation.finish()
        } catch where isCancel(error) {
            continuation.finish(throwing: CancellationError())
        } catch where !hasGivenPiece {
            let reason = kind(of: error)
            logger.notice("Claude could not answer either (\(reason, privacy: .public)), so Codex's failure ends it")
            continuation.finish(throwing: codexError)
        } catch {
            continuation.finish(throwing: error)
        }
    }

    private static func isCancel(_ error: any Error) -> Bool {
        Task.isCancelled || error is CancellationError || (error as? URLError)?.code == .cancelled
    }

    private static func kind(of error: any Error) -> String {
        guard error is BrainError else { return "unexpected" }
        return String(describing: error).prefix { $0 != "(" }.description
    }
}
