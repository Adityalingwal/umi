import CryptoKit
import Foundation

// What a kept conversation (the Claude CLI's running process, Codex's thread) was last given of the memory, the chat's
// note and the given files. A later question carries the memory and the note only when their text differs from what the
// conversation last got; the conversation is fed the rest every time. Any change in the given files' texts (a new set,
// a file changed in place, a file gone or no longer readable, the set becoming empty) ends the conversation: a new one
// starts and gets the files as a first question does.
nonisolated struct KeptContext: Sendable {
    struct Changes: Sendable {
        let memory: Bool
        let note: Bool
    }

    private var memory: Data?
    private var note: Data?
    private var files: [Data] = []

    // Records what the question carries as the conversation's latest, and says whether the memory and the note must be
    // sent now. A conversation that has been given nothing yet changes in both.
    mutating func take(from question: BrainQuestion) -> Changes {
        let newMemory = Self.digest([question.memoryText])
        let newNote = question.chatNoteText.map { Self.digest([$0]) }
        let newFiles = Self.filesDigests(of: question)
        defer {
            (memory, note, files) = (newMemory, newNote, newFiles)
        }
        return Changes(memory: newMemory != memory, note: newNote != nil && newNote != note)
    }

    func givesSameFiles(as question: BrainQuestion) -> Bool {
        files == Self.filesDigests(of: question)
    }

    private static func filesDigests(of question: BrainQuestion) -> [Data] {
        question.givenFileTexts.map { digest([$0]) }
    }

    private static func digest(_ texts: [String]) -> Data {
        Data(SHA256.hash(data: Data(texts.joined(separator: "\u{0}").utf8)))
    }
}
