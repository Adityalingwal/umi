// What the Mac's network status updates mean to a job. Only the change from "no internet" to "internet" wakes a job:
// an update that says the same again is nothing, and the first update after Umi opens is not a change.
nonisolated struct InternetSignal: Sendable, Equatable {
    enum Change: Equatable, Sendable {
        case first(isUp: Bool)
        case cameBack
        case wentAway
        case repeated
    }

    private var isUp: Bool?

    // Until the first update the internet is not said to be up.
    var saysUp: Bool {
        isUp == true
    }

    mutating func receive(_ isUp: Bool) -> Change {
        defer { self.isUp = isUp }
        guard let before = self.isUp else { return .first(isUp: isUp) }
        switch (before, isUp) {
        case (false, true): return .cameBack
        case (true, false): return .wentAway
        default: return .repeated
        }
    }
}
