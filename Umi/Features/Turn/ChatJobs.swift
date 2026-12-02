import Foundation
import OSLog

// The jobs as one question's answer may use them: a job it starts belongs to the question's chat, and only the job that
// chat was told about can be stopped or messaged from it.
struct ChatJobs {
    let jobs: Jobs
    let chatID: UUID
    let jobOfChat: UUID?

    func start(_ request: JobRequest, offering offered: [JobUserFile]) async -> JobStart {
        await jobs.start(request, offering: offered, fromChat: chatID)
    }

    func stop() -> Bool {
        guard let jobOfChat else { return false }
        return jobs.stop(jobOfChat)
    }

    func send(_ message: String) async -> JobAsk.Outcome {
        guard let jobOfChat else { return .noJobRunning }
        return await jobs.send(message, to: jobOfChat)
    }

    // What Umi says for the job tag of an answer: the brain's own line once it was done, or why nothing was done.
    func line(after ask: JobAsk, offering files: [JobUserFile]) async -> String? {
        let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Umi", category: "Turn")
        switch ask {
        case .start(let request):
            return await start(request, offering: files).line
        case .stop:
            logger.notice("The answer asks to stop the job")
            return ask.line(after: stop() ? .done : .noJobRunning)
        case .message(let message, _):
            logger.notice("The answer asks to pass a message to the job")
            return ask.line(after: await send(message))
        }
    }
}
