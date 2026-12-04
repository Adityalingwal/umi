import CryptoKit
import Foundation

// What a kept conversation (a running Claude process, later a Codex thread) was last given of the memory, the chat's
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
    private var files: Data?

    // Records what the question carries as the conversation's latest, and says which of the three it must send now.
    // A conversation that has been given nothing yet changes in all three.
    mutating func take(from question: BrainQuestion) -> Changes {
        let newMemory = Self.digest([question.memoryText])
        let newNote = question.chatNoteText.map { Self.digest([$0]) }
        let newFiles = Self.filesDigest(of: question)
        defer {
            (memory, note, files) = (newMemory, newNote, newFiles)
        }
        return Changes(memory: newMemory != memory, note: newNote != nil && newNote != note)
    }

    func givesSameFiles(as question: BrainQuestion) -> Bool {
        files == Self.filesDigest(of: question)
    }

    private static func filesDigest(of question: BrainQuestion) -> Data? {
        question.givenFileTexts.isEmpty ? nil : digest(question.givenFileTexts)
    }

    private static func digest(_ texts: [String]) -> Data {
        Data(SHA256.hash(data: Data(texts.joined(separator: "\u{0}").utf8)))
    }
}
