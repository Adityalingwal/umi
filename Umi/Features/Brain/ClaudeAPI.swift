import Foundation
import OSLog

final class ClaudeAPI {
    private static let startLimit = Duration.seconds(5)
    private static let longestErrorBody = 65_536

    private let bundleURL: URL
    private let session: URLSession
    private let failsOnPurpose: Bool
    private let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Umi", category: "Brain")
    private var expectations = ClaudeCacheExpectations()

    init(bundleURL: URL, session: URLSession, failsOnPurpose: Bool) {
        self.bundleURL = bundleURL
        self.session = session
        self.failsOnPurpose = failsOnPurpose
    }

    func key() async -> ClaudeAPIKey? {
        await ClaudeAPIKey.fromBundle(bundleURL)
    }

    // Throws a ClaudeAPIProblem only while no piece of the answer has reached the user; after that, a BrainError.
    func answer(_ question: BrainQuestion, key: ClaudeAPIKey, giving give: @escaping (String) -> Void) async throws {
        if failsOnPurpose {
            throw ClaudeAPIProblem.failedOnPurpose
        }
        try await send(ClaudeAPIRequest.make(for: question, key: key), giving: give)
    }

    // The second call of a 3D model, with the same fallback rule: a problem before any text means the CLI may try.
    func makeModel(_ model: ModelRequest, key: ClaudeAPIKey, giving give: @escaping (String) -> Void) async throws {
        if failsOnPurpose {
            throw ClaudeAPIProblem.failedOnPurpose
        }
        try await send(ClaudeAPIRequest.makeModel(for: model, key: key), giving: give)
    }

    private func send(_ request: ClaudeAPIRequest, giving give: @escaping (String) -> Void) async throws {
        let bytes = request.urlRequest.httpBody?.count ?? 0
        let pictures = request.pictureCount
        logger.notice("Sent Claude's API \(bytes, privacy: .public) bytes with \(pictures, privacy: .public) pictures")
        let tools = request.toolsText
        logger.notice("Claude's API tools: \(tools, privacy: .public)")
        if let cache = request.cache {
            logger.notice("""
                Claude's API request: \(cache.turns, privacy: .public) earlier turns, \
                \(cache.marks, privacy: .public) cache marks, \(cache.fileTexts, privacy: .public) given file texts \
                (in the new turn: \(cache.filesAreInNewTurn, privacy: .public))
                """)
        }
        let call = ClaudeAPICall(give: give, cache: request.cache)
        let reading = Task { try await read(request.urlRequest, in: call) }
        let deadline = Task {
            try? await Task.sleep(for: Self.startLimit)
            guard !Task.isCancelled, !call.isStarted else { return }
            call.isLate = true
            reading.cancel()
        }
        defer {
            deadline.cancel()
            reading.cancel()
        }
        do {
            try await withTaskCancellationHandler {
                try await reading.value
            } onCancel: {
                reading.cancel()
            }
        } catch {
            throw failure(error, in: call)
        }
    }

    private func failure(_ error: any Error, in call: ClaudeAPICall) -> any Error {
        if Task.isCancelled {
            logger.notice("The Claude API request was cancelled")
            logUsage(call.usage, when: "until the cancel")
            return CancellationError()
        }
        let problem: ClaudeAPIProblem
        switch error {
        case let error as ClaudeAPIProblem:
            problem = error
        case is CancellationError where call.isLate:
            problem = .slowStart
        case let error as URLError where error.code == .cancelled && call.isLate:
            problem = .slowStart
        case let error as URLError where error.code != .cancelled:
            problem = .cannotConnect(urlErrorCode: error.code.rawValue)
        default:
            return error
        }
        if call.isStarted {
            logUsage(call.usage, when: "until the failure")
        }
        guard call.hasReachedUser else { return problem }
        logger.error("Claude's API answer stopped: \(problem.reason, privacy: .public)")
        return problem.brainError
    }

    private func read(_ request: URLRequest, in call: ClaudeAPICall) async throws {
        let sent = ContinuousClock.now
        let (bytes, response) = try await session.bytes(for: request, delegate: ClaudeAPIRedirects())
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200 else {
            throw ClaudeAPIProblem.httpError(status: status, kind: await errorKind(in: bytes))
        }
        // AsyncBytes.lines also breaks at U+2028, U+2029 and U+0085, which JSON may carry raw inside a text.
        var line = Data()
        for try await byte in bytes {
            guard byte == UInt8(ascii: "\n") else {
                line.append(byte)
                continue
            }
            if line.last == UInt8(ascii: "\r") {
                line.removeLast()
            }
            let event = String(bytes: line, encoding: .utf8).map(ClaudeAPIEvent.init(line:)) ?? .other
            line.removeAll(keepingCapacity: true)
            if try handle(event, in: call, sentAt: sent) {
                return
            }
        }
        if !line.isEmpty, let last = String(bytes: line, encoding: .utf8),
           try handle(ClaudeAPIEvent(line: last), in: call, sentAt: sent) {
            return
        }
        throw ClaudeAPIProblem.endedEarly
    }

    // True once the answer has ended.
    private func handle(
        _ event: ClaudeAPIEvent,
        in call: ClaudeAPICall,
        sentAt sent: ContinuousClock.Instant
    ) throws -> Bool {
        switch event {
        case .started(let usage):
            call.isStarted = true
            call.usage = usage
            let waited = Self.milliseconds(since: sent)
            logger.notice("Claude's API stream started after \(waited, privacy: .public) ms")
            logCache(of: call, started: usage)
        case .text(let piece):
            call.add(piece)
        case .toolStarted(let name):
            logger.notice("Claude called \(ClaudeAPIWebTools.loggedName(name), privacy: .public)")
            call.toolStarted()
        case let .stopped(reason, usage):
            call.usage.update(with: usage)
            try stopped(for: reason, in: call)
        case .finished:
            call.finish()
            logUsage(call.usage, when: "for the answer")
            if call.isCut {
                throw BrainAnswerCut()
            }
            return true
        case .failed(let kind):
            throw ClaudeAPIProblem.streamError(kind)
        case .other:
            break
        }
        return false
    }

    // An answer cut at its length limit still ends, with its text so far.
    private func stopped(for reason: ClaudeAPIEvent.StopReason, in call: ClaudeAPICall) throws {
        logger.notice("Claude's API answer stopped for \(reason.rawValue, privacy: .public)")
        switch reason {
        case .refusal: throw ClaudeAPIProblem.refused
        case .pauseTurn: throw ClaudeAPIProblem.paused
        case .maxTokens: call.isCut = true
        default: break
        }
    }

    // Only the error's type is kept; its body is never logged.
    private func errorKind(in bytes: URLSession.AsyncBytes) async -> ClaudeAPIProblem.Kind {
        var body = Data()
        do {
            for try await byte in bytes {
                body.append(byte)
                if body.count > Self.longestErrorBody {
                    break
                }
            }
        } catch {
            logger.error("Claude's API error could not be read")
            return .unknown
        }
        let object = try? JSONSerialization.jsonObject(with: body) as? [String: Any]
        return ClaudeAPIProblem.Kind(object?["error"] as? [String: Any])
    }

    private func logUsage(_ usage: ClaudeAPIUsage, when: String) {
        let partial = usage.hasFinalCounts ? "" : ", partial: the stream ended before the API's final counts"
        logger.notice("""
            Claude's API tokens \(when, privacy: .public): input \(usage.input, privacy: .public), \
            cache write \(usage.cacheWrite, privacy: .public) \
            (for an hour \(usage.cacheWriteForAnHour, privacy: .public)), \
            cache read \(usage.cacheRead, privacy: .public), output \(usage.output, privacy: .public)\
            \(partial, privacy: .public)
            """)
        guard usage.hasFinalCounts else {
            logger.notice("""
                Claude's API web use \(when, privacy: .public): unknown, the stream ended before the API counted it
                """)
            return
        }
        logger.notice("""
            Claude's API web use \(when, privacy: .public): \(usage.webSearches, privacy: .public) searches, \
            \(usage.webFetches, privacy: .public) page fetches
            """)
    }

    // From the stream's start, which counts only this request's own cache; an answer that looked something up counts
    // more at its end, for the extra calls it made.
    private func logCache(of call: ClaudeAPICall, started usage: ClaudeAPIUsage) {
        guard let cache = call.cache else { return }
        let judgement = expectations.judge(cache, started: usage)
        let name = judgement.isShort ? "Claude's API cache WARNING, read is below expected" : "Claude's API cache"
        let line = """
            \(name): expected \(judgement.expected) tokens read, read \(judgement.read), \
            written \(judgement.written); \(judgement.reason)
            """
        if judgement.isShort {
            logger.warning("\(line, privacy: .public)")
        } else {
            logger.notice("\(line, privacy: .public)")
        }
    }

    private static func milliseconds(since instant: ContinuousClock.Instant) -> Int {
        Int((instant.duration(to: .now) / .milliseconds(1)).rounded())
    }
}
