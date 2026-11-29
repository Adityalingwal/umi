nonisolated enum GivenFileReading: Sendable {
    enum Problem: String, Error {
        case kind
        case noText = "no text"
        case tooManyPages = "too many pages"
        case tooMuchText = "too much text"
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
