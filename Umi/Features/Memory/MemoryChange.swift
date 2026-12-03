// What an answer asked of the memory, read from its tags and made only once the answer has ended as it should.
nonisolated enum MemoryChange: Equatable, Sendable {
    case save(kind: MemoryKind, text: String)
    case replace(id: Int, kind: MemoryKind, text: String)
    case forget(id: Int)
}
