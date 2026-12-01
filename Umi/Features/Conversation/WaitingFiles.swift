import Foundation
import OSLog

// The files waiting above each chat's field for its next question, for this run only, and the files of each question
// still unanswered, so a question that gets no answer can give them back to its chat.
struct WaitingFiles {
    private var waiting: [UUID: [WaitingFile]] = [:]
    private var unanswered: [ChatMessage.ID: (chatID: UUID, files: [WaitingFile])] = [:]
    private let logger: Logger

    init(logger: Logger) {
        self.logger = logger
    }

    func files(of chatID: UUID) -> [WaitingFile] {
        waiting[chatID] ?? []
    }

    mutating func add(_ sources: [WaitingFile.Source], to chatID: UUID) {
        waiting[chatID, default: []] += sources.map { WaitingFile(id: UUID(), source: $0) }
        let count = files(of: chatID).count
        logger.notice("Files wait for the chat's next question: \(count, privacy: .public)")
    }

    mutating func remove(_ id: WaitingFile.ID, from chatID: UUID) {
        waiting[chatID]?.removeAll { $0.id == id }
        let count = files(of: chatID).count
        logger.notice("A waiting file was taken away: \(count, privacy: .public) left")
    }

    mutating func takeAll(from chatID: UUID) -> [WaitingFile] {
        waiting.removeValue(forKey: chatID) ?? []
    }

    // Kept until the question ends, so a question that gets no answer can give them back.
    mutating func hold(_ taken: [WaitingFile], for questionID: ChatMessage.ID, inChat chatID: UUID) {
        guard !taken.isEmpty else { return }
        unanswered[questionID] = (chatID, taken)
    }

    // Files go back to the chat the question was asked in, whichever chat is open.
    mutating func end(_ questionID: ChatMessage.ID, givingBack: Bool) {
        guard let (chatID, taken) = unanswered.removeValue(forKey: questionID), givingBack else { return }
        waiting[chatID] = taken + files(of: chatID)
        logger.notice("The question got no answer, so its files wait again: \(taken.count, privacy: .public)")
    }

    // An empty chat that was left is gone, with what waited in it.
    mutating func forget(_ chatID: UUID) {
        guard waiting.removeValue(forKey: chatID) != nil else { return }
        logger.notice("The waiting files of an empty chat that was left are forgotten")
    }

    mutating func move(from oldChat: UUID, to newChat: UUID) {
        guard let files = waiting.removeValue(forKey: oldChat) else { return }
        waiting[newChat, default: []] += files
    }

    mutating func clear() {
        waiting.removeAll()
        unanswered.removeAll()
    }
}
