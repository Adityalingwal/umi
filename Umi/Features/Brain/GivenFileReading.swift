nonisolated enum GivenFileReading: Sendable {
    enum Problem: String, Error {
        case kind
        case noText = "no text"
        case tooManyPages = "too many pages"
        case tooMuchText = "too much text"
        case cannotOpen = "cannot open"
        // The file was moved or deleted since it was given.
        case notFound = "not found"
    }

    case read(GivenFile)
    case cannotRead(name: String, kind: GivenFileKind, problem: Problem)
}
