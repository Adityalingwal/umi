import CryptoKit
import Foundation

// What a kept conversation (a running Claude process, later a Codex thread) was last given of the three things that
// sit once in a chat: the memory, the chat's note and the newest given files. A later question carries one of them only
// when its text differs from what the conversation last got; the conversation is fed the rest every time.
nonisolated struct KeptContext: Sendable {
    struct Changes: Sendable {
        let memory: Bool
        let note: Bool
        let files: Bool
    }

    private var memory: Data?
    private var note: Data?
    private var files: Data?

    // Records what the question carries as the conversation's latest, and says which of the three it must send now.
    // A conversation that has been given nothing yet changes in all three.
    mutating func take(from question: BrainQuestion) -> Changes {
        let newMemory = Self.digest([question.memoryText])
        let newNote = question.chatNoteText.map { Self.digest([$0]) }
        let newFiles = question.givenFileTexts.isEmpty ? nil : Self.digest(question.givenFileTexts)
        defer {
            (memory, note, files) = (newMemory, newNote, newFiles)
        }
        return Changes(memory: newMemory != memory, note: newNote != nil && newNote != note,
                       files: newFiles != nil && newFiles != files)
    }

    private static func digest(_ texts: [String]) -> Data {
        Data(SHA256.hash(data: Data(texts.joined(separator: "\u{0}").utf8)))
    }
}
