import Foundation
import OSLog

final class ClaudeRelay {
    enum Road: String {
        case api = "the API"
        case cli = "the CLI"
    }

    private let continuation: AsyncThrowingStream<String, any Error>.Continuation
    private let start = ContinuousClock.now
    private let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Umi", category: "Brain")
    private var hasGivenText = false
    var road = Road.cli

    init(continuation: AsyncThrowingStream<String, any Error>.Continuation) {
        self.continuation = continuation
    }

    func give(_ piece: String) {
        if !hasGivenText {
            hasGivenText = true
            let waited = Int((start.duration(to: .now) / .milliseconds(1)).rounded())
            let road = road.rawValue
            logger.notice(
                "Claude's first text came over \(road, privacy: .public) after \(waited, privacy: .public) ms"
            )
        }
        continuation.yield(piece)
    }
}
