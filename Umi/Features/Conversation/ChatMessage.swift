import Foundation

nonisolated struct ChatMessage: Identifiable, Equatable, Sendable {
    enum Author: String, Codable, Sendable {
        case user
        case umi
    }

    // An answer has the way of the question it answers.
    enum Way: String, Codable, Sendable {
        case spoken
        case typed
    }

    let id: UUID
    let author: Author
    var text: String
    let time: Date
    let way: Way
    let isFailureLine: Bool
    let files: [SentFile]
    // Set only on Umi's line about a job's end, which answers no question.
    var madeFiles: MadeFiles?
    // The web pages an answer used, at most five.
    var sources: [AnswerSource] = []
    // Set only on the first message of a chat started from an earlier chat; its files are the files taken along.
    var note: ChatNote?
    // Set on the answer of a question that was answered with a drawing, as far as it was drawn.
    var drawing: ChatDrawing?
    // What Umi did with its memory while it answered, such as "Remembered: ...", shown under the answer.
    var memoryLines: [String] = []

    var isAnswer: Bool {
        author == .umi && !isFailureLine && madeFiles == nil && note == nil
    }
}
