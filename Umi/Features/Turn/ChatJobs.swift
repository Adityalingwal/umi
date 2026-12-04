import Foundation
import OSLog

// The jobs as one question's answer may use them: a job it starts belongs to the question's chat, and only the jobs
// that chat was told about can be stopped, messaged or woken from it.
struct ChatJobs {
    let jobs: Jobs
    let chatID: UUID
    // The chat's jobs the question was told about, newest first.
    let told: [Job]
    private static let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Umi", category: "Turn")

    func start(_ request: JobRequest, offering offered: [JobUserFile]) async -> JobStart {
        await jobs.start(request, offering: offered, fromChat: chatID)
    }

    func stop() -> Bool {
        guard let id = workingID else { return false }
        return jobs.stop(id)
    }

    // The brain names the job it means by the reference the brief gave it; the code finds it among the chat's own.
    // With no reference it is the working job, else the newest. A reference that is none of theirs reaches no job.
    func send(_ message: String, toJobReferenced reference: String?) async -> JobAsk.Outcome {
        guard let reference else {
            guard let id = workingID ?? told.first?.id else { return .noJobRunning }
            return await jobs.send(message, to: id)
        }
        Self.logger.notice("The message names the job by its reference \(reference, privacy: .public)")
        guard let job = JobReference.job(reference, in: told) else {
            Self.logger.notice("The message names a job that is none of the chat's")
            return .noSuchJob
        }
        return await jobs.send(message, to: job.id)
    }

    // What Umi says for the job tag of an answer: the brain's own line once it was done, or why nothing was done.
    func line(after ask: JobAsk, offering files: [JobUserFile]) async -> String? {
        switch ask {
        case .start(let request):
            return await start(request, offering: files).line
        case .stop:
            Self.logger.notice("The answer asks to stop the job")
            return ask.line(after: stop() ? .done : .noJobRunning)
        case .message(let message, let reference, _):
            Self.logger.notice("The answer asks to pass a message to a job")
            return ask.line(after: await send(message, toJobReferenced: reference))
        }
    }

    private var workingID: UUID? {
        told.first { jobs.job($0.id)?.isWorking == true }?.id
    }
}
