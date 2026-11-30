import Foundation
import Observation
import OSLog

@Observable
final class Conversation {
    private static let exchangesForBrain = 20

    private(set) var messages: [ChatMessage] = []
    private(set) var waitingFiles: [WaitingFile] = []
    @ObservationIgnored private let file: ChatFile
    @ObservationIgnored private var saving: Task<Void, Never>?
    @ObservationIgnored private var hasUnwrittenAnswer = false
    // A question's files until its answer is kept, so a question that gets no answer can give them back.
    @ObservationIgnored private var unansweredFiles: [ChatMessage.ID: [WaitingFile]] = [:]
    @ObservationIgnored private let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "Umi",
        category: "Conversation"
    )

    init(file: ChatFile) {
        self.file = file
    }

    var exchanges: [Exchange] {
        let pairs = messages.indices.dropFirst().compactMap { index -> Exchange? in
            let question = messages[index - 1]
            let answer = messages[index]
            guard question.author == .user, answer.isAnswer else { return nil }
            return Exchange(question: question.text, answer: answer.text)
        }
        return Array(pairs.suffix(Self.exchangesForBrain))
    }

    // Runs once, before any question is taken, so no save can replace the file before it is read.
    func load() async {
        switch await file.read() {
        case .noFile:
            logger.notice("There is no saved chat yet")
        case .messages(let saved):
            messages = saved
            logger.notice("The saved chat was read: \(saved.count, privacy: .public) messages")
        case .setAside:
            logger.error("The saved chat could not be read: it was set aside as chat-unreadable.json")
            logger.notice("The chat starts empty")
        case .unreadable:
            logger.error("The saved chat could not be read nor set aside: the chat starts empty")
        }
    }

    func addWaitingFiles(_ sources: [WaitingFile.Source]) {
        guard !sources.isEmpty else { return }
        waitingFiles += sources.map { WaitingFile(id: UUID(), source: $0) }
        logger.notice("Files wait for the next question: \(self.waitingFiles.count, privacy: .public)")
    }

    func removeWaitingFile(_ id: WaitingFile.ID) {
        waitingFiles.removeAll { $0.id == id }
        logger.notice("A waiting file was taken away: \(self.waitingFiles.count, privacy: .public) left")
    }

    // The waiting files are taken only with a question's words, so a silent hold or Esc leaves them waiting.
    func addQuestionWithWaitingFiles(
        _ text: String,
        way: ChatMessage.Way,
        takingFiles: Bool
    ) -> (id: ChatMessage.ID, files: [WaitingFile]) {
        let files = takingFiles ? waitingFiles : []
        waitingFiles.removeAll { file in files.contains { $0.id == file.id } }
        let id = addQuestion(text, way: way, files: files.map(\.sent))
        if !files.isEmpty {
            unansweredFiles[id] = files
        }
        return (id, files)
    }

    func addQuestion(_ text: String, way: ChatMessage.Way, files: [SentFile] = []) -> ChatMessage.ID {
        let question = ChatMessage(
            id: UUID(), author: .user, text: text, time: .now, way: way, isFailureLine: false, files: files
        )
        messages.append(question)
        save()
        return question.id
    }

    func writeAnswer(_ text: String, sources: [AnswerSource] = [], to questionID: ChatMessage.ID) {
        let answer = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !answer.isEmpty, let index = messages.firstIndex(where: { $0.id == questionID }) else { return }
        let answerIndex = messages.index(after: index)
        if answerIndex < messages.endIndex, messages[answerIndex].isAnswer {
            guard messages[answerIndex].text != answer || messages[answerIndex].sources != sources else { return }
            messages[answerIndex].text = answer
            messages[answerIndex].sources = sources
            hasUnwrittenAnswer = true
        } else {
            let way = messages[index].way
            let message = ChatMessage(
                id: UUID(), author: .umi, text: answer, time: .now, way: way, isFailureLine: false, files: [],
                sources: sources
            )
            messages.insert(message, at: answerIndex)
            hasUnwrittenAnswer = true
        }
    }

    func addFailureLine(_ line: String, under questionID: ChatMessage.ID) {
        guard let index = messages.firstIndex(where: { $0.id == questionID }) else { return }
        var lineIndex = messages.index(after: index)
        if lineIndex < messages.endIndex, messages[lineIndex].author == .umi, messages[lineIndex].madeFiles == nil {
            lineIndex = messages.index(after: lineIndex)
        }
        let message = ChatMessage(
            id: UUID(), author: .umi, text: line, time: .now, way: .typed, isFailureLine: true, files: []
        )
        messages.insert(message, at: lineIndex)
        logger.notice("A failure line shows under the typed question, for this run only")
    }

    // An answer the user sees, not a failure line; it is kept when the question ends.
    func hasAnswer(to questionID: ChatMessage.ID) -> Bool {
        guard let index = messages.firstIndex(where: { $0.id == questionID }) else { return false }
        let answerIndex = messages.index(after: index)
        return answerIndex < messages.endIndex && messages[answerIndex].isAnswer
    }

    // True when the question got an answer and is kept; otherwise its files wait again for the next question.
    @discardableResult
    func endAnswer(to questionID: ChatMessage.ID) -> Bool {
        let files = unansweredFiles.removeValue(forKey: questionID) ?? []
        guard let index = messages.firstIndex(where: { $0.id == questionID }) else { return false }
        let answerIndex = messages.index(after: index)
        guard answerIndex < messages.endIndex, messages[answerIndex].author == .umi,
              messages[answerIndex].madeFiles == nil else {
            messages.remove(at: index)
            save()
            logger.notice("No answer text arrived, so the exchange was not kept")
            giveBack(files)
            return false
        }
        guard !messages[answerIndex].isFailureLine else {
            giveBack(files)
            return false
        }
        save()
        let characters = messages[answerIndex].text.count
        let kept = messages.count
        logger.notice("Kept an exchange: \(characters, privacy: .public) answer characters")
        logger.notice("The chat holds \(kept, privacy: .public) messages")
        return true
    }

    // A job's line is added when the job's output is over, after whatever the chat holds then; a question still
    // being answered gets its answer right under it, above this line.
    func addJobLine(_ text: String, madeFiles: MadeFiles) {
        let line = ChatMessage(
            id: UUID(), author: .umi, text: text, time: .now, way: .spoken, isFailureLine: false, files: [],
            madeFiles: madeFiles
        )
        messages.append(line)
        save()
        logger.notice("A job's line was added to the chat with \(madeFiles.names.count, privacy: .public) files")
    }

    private func giveBack(_ files: [WaitingFile]) {
        guard !files.isEmpty else { return }
        waitingFiles = files + waitingFiles
        logger.notice("The question got no answer, so its files wait again: \(files.count, privacy: .public)")
    }

    func clear() {
        messages.removeAll()
        waitingFiles.removeAll()
        unansweredFiles.removeAll()
        hasUnwrittenAnswer = false
        let previous = saving
        saving = Task { [file, logger] in
            await previous?.value
            do {
                try await file.clear()
                logger.notice("The saved chat was emptied, and no set-aside file is left")
            } catch {
                logger.error("The saved chat could not be emptied: \(Self.code(of: error), privacy: .public)")
            }
        }
        logger.notice("The chat was cleared")
    }

    func saved() async {
        await saving?.value
    }

    // At quit an answer may still be written or read aloud; it is kept as far as the chat shows it.
    func saveAnswerBeforeQuit() async {
        if hasUnwrittenAnswer {
            save()
            logger.notice("At quit, the answer as far as it was written was saved")
        }
        await saving?.value
    }

    // Failure lines are for this run only; they are never written.
    private func save() {
        let kept = messages.filter { !$0.isFailureLine }
        hasUnwrittenAnswer = false
        let previous = saving
        saving = Task { [file, logger] in
            await previous?.value
            do {
                try await file.write(kept)
            } catch {
                logger.error("The chat could not be saved: \(Self.code(of: error), privacy: .public)")
            }
        }
    }

    // Only the error's domain and code: its description can hold a path or the file's text.
    private nonisolated static func code(of error: any Error) -> String {
        let error = error as NSError
        return "\(error.domain) \(error.code)"
    }
}
