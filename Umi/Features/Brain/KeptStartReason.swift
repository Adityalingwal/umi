// Why a question was not answered by the kept conversation (the Claude CLI's process or Codex's thread): the words the
// log gives, never a text of the chat.
nonisolated enum KeptStartReason: String {
    case firstInChat = "first question of the chat in use"
    case otherChat = "the kept conversation was for another chat"
    case windowMoved = "the window's start moved"
    case answeredElsewhere = "an exchange was answered elsewhere"
    case askedAgain = "the exchanges did not grow by one"
    case notRunning = "the kept conversation was not running"
    case filesChanged = "the given files changed"
    case afterDocumentTurn = "the last turn carried the front window's document"
    case afterFailureOrCancel = "the last answer did not end as it should"
    case brainSwitched = "the brain was switched"
    case loginChanged = "the login changed"
    case threadGone = "Codex no longer had the kept thread"
    case threadStalled = "Codex was silent after the question"
    case connectionEnded = "Codex's connection ended before the answer began"
}
