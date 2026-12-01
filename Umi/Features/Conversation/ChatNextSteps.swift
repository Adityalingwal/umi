import Foundation

// The follow-up questions of each chat's newest answer, kept in memory only: they are not saved, searched or carried to
// the brain. A chat's questions go as soon as a question is asked in it.
struct ChatNextSteps {
    private struct Entry {
        let answerID: ChatMessage.ID
        let questions: [String]
    }

    private var entries: [UUID: Entry] = [:]

    // Shown only while the answer they came with is still the chat's newest message.
    func questions(ofChat chatID: UUID, endingWith newestID: ChatMessage.ID?) -> [String] {
        guard let entry = entries[chatID], entry.answerID == newestID else { return [] }
        return entry.questions
    }

    mutating func set(_ questions: [String], after answerID: ChatMessage.ID, inChat chatID: UUID) {
        entries[chatID] = Entry(answerID: answerID, questions: questions)
    }

    // True once, for a question the chat offers: a second click on it finds nothing.
    mutating func take(_ question: String, fromChat chatID: UUID) -> Bool {
        guard entries[chatID]?.questions.contains(question) == true else { return false }
        entries[chatID] = nil
        return true
    }

    mutating func remove(fromChat chatID: UUID) {
        entries[chatID] = nil
    }

    mutating func removeAll() {
        entries.removeAll()
    }
}
