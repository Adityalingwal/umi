import Foundation
import OSLog

// While a job works, only its own work folder is listed again every second, so its card shows each file as it appears.
// The log gets the count when it changes, never a file's name or text.
final class JobFolderWatch {
    private static let interval = Duration.seconds(1)

    private let runner: ClaudeJobRunner
    private let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Umi", category: "Jobs")
    private var watching: Task<Void, Never>?

    init(runner: ClaudeJobRunner) {
        self.runner = runner
    }

    func start(jobID: UUID, changed: @escaping ([JobFile]) -> Void) {
        stop()
        watching = Task { [weak self] in
            var listed: [JobFile] = []
            var previous: [JobFile] = []
            var failure: Int?
            while !Task.isCancelled {
                try? await Task.sleep(for: Self.interval)
                guard !Task.isCancelled, let self else { return }
                do {
                    let all = try await runner.files(jobID: jobID)
                    failure = nil
                    // A file shows once two listings in a row hold it: the job writes a file under a passing name and
                    // renames it, and that name must not flash on the card.
                    let files = all.filter(previous.contains)
                    previous = all
                    guard !Task.isCancelled, files != listed else { continue }
                    listed = files
                    logger.notice("While the job works, its folder holds \(files.count, privacy: .public) files")
                    changed(files)
                } catch {
                    let code = (error as NSError).code
                    guard code != failure else { continue }
                    failure = code
                    logger.error("While the job works, its folder could not be listed: \(code, privacy: .public)")
                }
            }
        }
    }

    func stop() {
        watching?.cancel()
        watching = nil
    }
}
