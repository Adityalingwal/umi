import Foundation
import OSLog

// The jobs as one question's answer may use them: a job it starts belongs to the question's chat, and only the jobs
// that chat was told about can be stopped, messaged or woken from it.
struct ChatJobs {
    let jobs: Jobs
    let chatID: UUID
    // The chat's jobs the question was told about, newest first.
    let told: [Job]

    func start(_ request: JobRequest, offering offered: [JobUserFile]) async -> JobStart {
        await jobs.start(request, offering: offered, fromChat: chatID)
    }

    func stop() -> Bool {
        guard let id = workingID else { return false }
        return jobs.stop(id)
    }

    // The brain names the job it means; the code finds it among the chat's own. With no name it is the working job,
    // else the newest. A name that is none of theirs reaches no job.
    func send(_ message: String, toJobNamed name: String?) async -> JobAsk.Outcome {
        guard let id = target(named: name) else { return .noJobRunning }
        return await jobs.send(message, to: id)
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
        case .message(let message, let name, _):
            logger.notice("The answer asks to pass a message to a job")
            return ask.line(after: await send(message, toJobNamed: name))
        }
    }

    private var workingID: UUID? {
        told.first { jobs.job($0.id)?.isWorking == true }?.id
    }

    private func target(named name: String?) -> UUID? {
        guard let name else { return workingID ?? told.first?.id }
        let options: String.CompareOptions = [.caseInsensitive, .diacriticInsensitive]
        return told.first { $0.name.compare(name, options: options) == .orderedSame }?.id
    }
}
