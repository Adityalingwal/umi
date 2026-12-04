import Foundation
import OSLog

// A silent network leaves the job's Claude waiting for ever after it says it got no response, so Umi ends its
// process when nothing more comes. Any event that arrives first sets the watch aside.
final class JobSilenceWatch {
    // Claude's own wait for a first reply is 181 seconds, so a request that is alive says something within it.
    static let defaultLimit = Duration.seconds(200)

    private let limit: Duration
    private var waiting: Task<Void, Never>?
    private let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Umi", category: "Jobs")
    private(set) var hasEndedTheProcess = false

    init(limit: Duration) {
        self.limit = limit
    }

    func arm(_ process: JobProcess) {
        disarm()
        logger.notice("The job's Claude got no response to a request: Umi waits for more from it")
        waiting = Task { [weak self, limit] in
            do {
                try await Task.sleep(for: limit)
            } catch {
                return
            }
            self?.endSilentProcess(process)
        }
    }

    func disarm() {
        waiting?.cancel()
        waiting = nil
    }

    private func endSilentProcess(_ process: JobProcess) {
        waiting = nil
        hasEndedTheProcess = true
        let seconds = limit.components.seconds
        logger.error("The job's Claude said nothing for \(seconds, privacy: .public) seconds, so its process is ended")
        process.stop()
    }
}
