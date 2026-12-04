// How carrying a job on went.
nonisolated enum JobWake: Equatable, Sendable {
    case woke
    // Another job is working, or Claude cannot be used: nothing was woken.
    case refused(JobStart.Refusal)
    // The job is not one that keeps its conversation, or it is not in the list.
    case cannotBeWoken
    case cancelled
}
