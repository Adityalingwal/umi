nonisolated struct JobRequest: Equatable, Sendable {
    let name: String
    let task: String
    let startLine: String?
    // The names of the files the user gave that the job is about, as the brain wrote them.
    var fileNames: [String] = []
}
