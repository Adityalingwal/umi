// One note that waits for the user's Yes: Umi's own offer, or a replace the user asked for that did not fit until the
// old note goes. Both words are cleaned like a note's.
nonisolated struct MemoryOffer: Equatable, Sendable {
    struct Replaced: Equatable, Sendable {
        let id: Int
        let text: String
    }

    let kind: MemoryKind
    let text: String
    let replaced: Replaced?
    // The user asked for it: it is never kept as a declined offer, and its answer gets "Memory is full" if it ends
    // without a Yes.
    let wasAsked: Bool

    var question: String {
        replaced.map { "Replace '\($0.text)' with '\(text)'?" } ?? "Remember: \(text)?"
    }
}
