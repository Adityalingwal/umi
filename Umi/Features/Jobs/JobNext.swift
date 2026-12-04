// What happens to a job whose run ended without its report: the one place that decides it.
nonisolated enum JobNext: Equatable, Sendable {
    case end
    case waitForInternet
    case retry

    static func after(_ failure: JobFailure, internetSaysUp: Bool, hasUsedRetry: Bool) -> JobNext {
        switch failure {
        case .notSignedIn, .limitReached, .umiQuit:
            .end
        case .noInternet:
            internetSaysUp ? (hasUsedRetry ? .end : .retry) : .waitForInternet
        case .claudeError, .endedEarly, .noReport:
            hasUsedRetry ? .end : .retry
        }
    }
}

extension Job {
    // A retry is spent the moment it is chosen, so a retry that fails ends the job, also after a wait for the
    // internet in between. A job that keeps no conversation cannot be carried on.
    mutating func decide(after failure: JobFailure, internetSaysUp: Bool) -> JobNext {
        guard keepsConversation else { return .end }
        let next = JobNext.after(failure, internetSaysUp: internetSaysUp, hasUsedRetry: hasUsedRetry)
        if next == .retry {
            hasUsedRetry = true
        }
        return next
    }
}
