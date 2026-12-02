nonisolated enum ModelError: Error {
    // The first call's line could not be read, so no title is known.
    case unreadableRequest
    // Anything that stopped the model from being made or shown: a failed answer, the token limit, a page that breaks.
    case failed(title: String)

    // What a log may say: never the title.
    var kind: String {
        switch self {
        case .unreadableRequest: "unreadable request"
        case .failed: "failed"
        }
    }
}
