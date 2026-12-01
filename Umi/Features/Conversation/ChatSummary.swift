import Foundation

// A chat as the left column lists it: by the name it was given, or, until it has one, by the first words of its first
// question, with its marks.
nonisolated struct ChatSummary: Identifiable, Equatable, Sendable {
    let id: UUID
    let name: String
    // The name the brain or the user gave, kept in the store; nil while the first words stand in.
    let givenName: String?
    let lastActivity: Date
    let marks: ChatMarks
    private let firstWords: String

    init(id: UUID, firstWords text: String, givenName: String?, lastActivity: Date, marks: ChatMarks = ChatMarks()) {
        self.id = id
        self.givenName = givenName
        firstWords = ChatNames.oneLine(text) ?? ""
        name = givenName ?? firstWords
        self.lastActivity = lastActivity
        self.marks = marks
    }

    // A failure line is for this run only, so it is no activity of the kept chat. A chat started from a note and not
    // asked anything yet is listed by the note's first words.
    init?(id: UUID, messages: [ChatMessage], givenName: String?, marks: ChatMarks) {
        let kept = messages.filter { !$0.isFailureLine }
        guard let last = kept.map(\.time).max() else { return nil }
        let first = kept.first { $0.author == .user } ?? kept[0]
        let firstWords = first.note?.text ?? first.text
        self.init(id: id, firstWords: firstWords, givenName: givenName, lastActivity: last, marks: marks)
    }

    func with(name givenName: String?, marks: ChatMarks) -> ChatSummary {
        ChatSummary(id: id, firstWords: firstWords, givenName: givenName, lastActivity: lastActivity, marks: marks)
    }
}
