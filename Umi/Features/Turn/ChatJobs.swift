import Foundation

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
}
