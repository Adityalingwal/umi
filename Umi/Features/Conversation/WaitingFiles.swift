import Foundation
import OSLog

// The files waiting above the field for the next question, and the files of each question still unanswered, so a
// question that gets no answer can give them back.
struct WaitingFiles {
    private(set) var files: [WaitingFile] = []
    private var unanswered: [ChatMessage.ID: [WaitingFile]] = [:]
    private let logger: Logger

    init(logger: Logger) {
        self.logger = logger
    }

    mutating func add(_ sources: [WaitingFile.Source]) {
        files += sources.map { WaitingFile(id: UUID(), source: $0) }
        let count = files.count
        logger.notice("Files wait for the next question: \(count, privacy: .public)")
    }

    mutating func remove(_ id: WaitingFile.ID) {
        files.removeAll { $0.id == id }
        let count = files.count
        logger.notice("A waiting file was taken away: \(count, privacy: .public) left")
    }

    mutating func takeAll() -> [WaitingFile] {
        defer { files = [] }
        return files
    }

    // Kept until the question ends, so a question that gets no answer can give them back.
    mutating func hold(_ taken: [WaitingFile], for questionID: ChatMessage.ID) {
        guard !taken.isEmpty else { return }
        unanswered[questionID] = taken
    }

    // Files go back only to the chat that is open; a chat that was left forgets them.
    mutating func end(_ questionID: ChatMessage.ID, givingBack: Bool, isInOpenChat: Bool) {
        let taken = unanswered.removeValue(forKey: questionID) ?? []
        guard givingBack, !taken.isEmpty else { return }
        guard isInOpenChat else {
            logger.notice("The question got no answer in a chat that was left, so its files are forgotten")
            return
        }
        files = taken + files
        logger.notice("The question got no answer, so its files wait again: \(taken.count, privacy: .public)")
    }

    // Until each chat keeps its own files, they are left with the chat that was left.
    mutating func leave() {
        guard !files.isEmpty else { return }
        files.removeAll()
        logger.notice("The waiting files were left with the chat that was left")
    }

    mutating func clear() {
        files.removeAll()
        unanswered.removeAll()
    }
}
