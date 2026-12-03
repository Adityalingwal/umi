// What an answer asked of the memory, read from its tags and made only once the answer has ended as it should. An
// offer is not made by the memory: it becomes a card that asks the user first.
nonisolated enum MemoryChange: Equatable, Sendable {
    case save(kind: MemoryKind, text: String)
    case replace(id: Int, kind: MemoryKind, text: String)
    case forget(id: Int)
    case offer(kind: MemoryKind, text: String, replaces: Int?)

    var isOffer: Bool {
        if case .offer = self { true } else { false }
    }
}
