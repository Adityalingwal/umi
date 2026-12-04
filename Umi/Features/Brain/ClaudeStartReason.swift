// Why a question was not answered by the kept process: the words the log gives, never a text of the chat.
nonisolated enum ClaudeStartReason: String {
    case firstInChat = "first question of the chat in use"
    case otherChat = "the kept process was for another chat"
    case windowMoved = "the window's start moved"
    case answeredElsewhere = "an exchange was answered elsewhere"
    case askedAgain = "the exchanges did not grow by one"
    case notRunning = "the kept process was not running"
    case filesChanged = "the given files changed"
    case afterDocumentTurn = "the last turn carried the front window's document"
    case afterFailureOrCancel = "the last answer did not end as it should"
}
