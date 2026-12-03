final class ClaudeAPICall {
    private let give: (String) -> Void
    private var opening = ClaudeAPIOpening()
    private var gap = LookupGap()
    var isStarted = false
    var isLate = false
    var isCut = false
    var usage = ClaudeAPIUsage(nil)
    // Only a question's request has a chat to expect a cache for.
    let cache: ClaudeCacheRequest?

    var hasReachedUser: Bool { opening.hasReachedUser }

    init(give: @escaping (String) -> Void, cache: ClaudeCacheRequest?) {
        self.give = give
        self.cache = cache
    }

    func add(_ piece: String) {
        for part in gap.pieces(for: piece) {
            if let shown = opening.add(part) {
                give(shown)
            }
        }
    }

    func toolStarted() {
        gap.toolStarted()
    }

    func finish() {
        if let rest = opening.rest() {
            give(rest)
        }
    }
}
