// Why a job is carried on. Every way in goes through `Jobs.wake`, and none starts a new job.
nonisolated enum JobCarryOn: Equatable, Sendable {
    // The user's own words, said or typed.
    case words(String)
    case tryAgain
    case opening
    case internetBack
    case retry

    // The user's own doing, which gives back Umi's one retry; Umi's own carry-ons never do.
    var isUsers: Bool {
        switch self {
        case .words, .tryAgain: true
        case .opening, .internetBack, .retry: false
        }
    }

    var words: String? {
        guard case .words(let words) = self else { return nil }
        return words
    }

    // What the job is told when it takes up its conversation again.
    var firstMessage: String {
        words ?? JobInstructions.carryOnMessage
    }

    // A fixed name for the log, never the user's words.
    var logName: String {
        switch self {
        case .words: "the user's words"
        case .tryAgain: "Try again"
        case .opening: "Umi opening"
        case .internetBack: "the internet back"
        case .retry: "Umi's retry"
        }
    }
}
