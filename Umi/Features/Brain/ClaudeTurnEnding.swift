// How far a turn was read when its answer ended for the user.
nonisolated enum ClaudeTurnEnding {
    // The answer's text ended; the turn's result is still to be read.
    case textEnded
    case resultCame(cacheRead: Int?, cacheCreated: Int?)
}
