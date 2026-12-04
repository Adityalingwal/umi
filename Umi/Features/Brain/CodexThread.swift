struct CodexThread {
    let connection: CodexConnection
    let id: String
    let model: String
    let login: CodexLoginStamp

    // The end of the id, which Codex makes from the time: threads started seconds apart differ there.
    var shortID: String { String(id.suffix(6)) }
}
