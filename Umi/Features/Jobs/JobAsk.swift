// What an answer's job tag asks Umi to do with a background job.
nonisolated enum JobAsk: Equatable, Sendable {
    // How a stop or a message went.
    enum Outcome: Equatable, Sendable {
        case done
        // The message woke a job that had ended, and it carries on.
        case woke
        case wakeRefused(JobStart.Refusal)
        case noJobRunning
        // The reference the tag gave is none of the chat's jobs, so no job was reached.
        case noSuchJob
        case notDelivered
        case cancelled
    }

    case start(JobRequest)
    case stop(say: String?)
    // The reference of the job it is for, as the brain wrote it, when the brain named one.
    case message(String, job: String?, say: String?)

    // The brain's own line once it was done, in the user's language; Umi's line when it could not be done.
    func line(after outcome: Outcome) -> String? {
        switch (self, outcome) {
        case (.start, _), (_, .cancelled): nil
        case (.stop(let say), .done): say ?? "I stopped the job."
        case (.stop, _): "No job is running, so there's nothing to stop."
        case (.message(_, _, let say), .done): say ?? "I passed that on to the job."
        case (.message(_, _, let say), .woke): say ?? "I woke the job up and passed that on."
        case (.message, .wakeRefused(let refusal)): JobStart.refused(refusal).line
        case (.message, .noJobRunning): "No job is running, so the message wasn't passed on."
        case (.message, .noSuchJob): "I couldn't tell which job you meant, so nothing was passed on."
        case (.message, .notDelivered): "The message couldn't reach the job."
        }
    }
}
