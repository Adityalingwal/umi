nonisolated enum GivenFileReading: Sendable {
    enum Problem: String, Error {
        case kind
        case noText = "no text"
        case tooLong = "too long"
        case cannotOpen = "cannot open"
    }

    case read(GivenFile)
    case cannotRead(name: String, kind: GivenFileKind, problem: Problem)

    var kind: GivenFileKind {
        switch self {
        case .read(let file): file.kind
        case .cannotRead(_, let kind, _): kind
        }
    }
}
