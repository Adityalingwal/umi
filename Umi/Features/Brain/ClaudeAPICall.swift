// One API answer while it streams: what is held back, whether the stream started, and the token counts.
final class ClaudeAPICall {
    private let give: (String) -> Void
    private var opening = ClaudeAPIOpening()
    var isStarted = false
    var isLate = false
    var usage = ClaudeAPIUsage(nil)

    var hasReachedUser: Bool { opening.hasReachedUser }

    init(give: @escaping (String) -> Void) {
        self.give = give
    }

    func add(_ piece: String) {
        if let shown = opening.add(piece) {
            give(shown)
        }
    }

    func finish() {
        if let rest = opening.rest() {
            give(rest)
        }
    }
}
