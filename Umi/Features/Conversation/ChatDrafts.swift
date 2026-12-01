import Foundation
import OSLog

// Each chat's next question as it is being made, for this run only: its half-typed text and the files waiting for it,
// and the questions its newest answer suggests.
struct ChatDrafts {
    private var texts: [UUID: String] = [:]
    var files: WaitingFiles
    var nextSteps = ChatNextSteps()

    init(logger: Logger) {
        files = WaitingFiles(logger: logger)
    }

    func text(of chatID: UUID) -> String {
        texts[chatID] ?? ""
    }

    mutating func setText(_ text: String, of chatID: UUID) {
        texts[chatID] = text.isEmpty ? nil : text
    }

    // An empty chat that was left is gone, with its draft.
    mutating func forget(_ chatID: UUID) {
        texts[chatID] = nil
        files.forget(chatID)
        nextSteps.remove(fromChat: chatID)
    }

    // A question asked before the chats were read was asked in the chat that was current at quit.
    mutating func move(from oldChat: UUID, to newChat: UUID) {
        texts[newChat] = texts.removeValue(forKey: oldChat)
        files.move(from: oldChat, to: newChat)
    }

    mutating func clear() {
        texts.removeAll()
        files.clear()
        nextSteps.removeAll()
    }
}
