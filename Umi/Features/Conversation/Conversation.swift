import Foundation
import Observation
import OSLog

@Observable
final class Conversation {
    private static let exchangesForBrain = 20

    private(set) var messages: [ChatMessage] = []
    private(set) var waitingFiles: [WaitingFile] = []
    @ObservationIgnored private let store: ChatStore
    @ObservationIgnored private var database: ChatDatabase?
    @ObservationIgnored private var chatID = UUID()
    @ObservationIgnored private var saving: Task<Void, Never>?
    @ObservationIgnored private var hasUnwrittenAnswer = false
    // A question's files until its answer is kept, so a question that gets no answer can give them back.
    @ObservationIgnored private var unansweredFiles: [ChatMessage.ID: [WaitingFile]] = [:]
    @ObservationIgnored private let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "Umi",
        category: "Conversation"
    )

    init(store: ChatStore) {
        self.store = store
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

    // Runs once, before any question is taken, so no save can replace the chat before it is read.
    func load() async {
        let opening = await store.open()
        database = opening.database
        ChatStoreLog(logger: logger).opened(opening)
        #if DEBUG
        await ChatStoreLog(logger: logger).checkSearch()
        #endif
        guard let saved = opening.chat else { return }
        chatID = saved.id
        messages = saved.messages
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

    // The waiting files are taken only with a question's words, so a silent hold or Esc leaves them waiting. Each
    // file a question takes gets an id of its own: a file given back after a failed question may be sent again.
    func addQuestionWithWaitingFiles(
        _ text: String,
        way: ChatMessage.Way,
        takingFiles: Bool
    ) -> (id: ChatMessage.ID, files: [WaitingFile]) {
        let files = takingFiles ? waitingFiles : []
        waitingFiles.removeAll { file in files.contains { $0.id == file.id } }
        let sent = files.map { SentFile(id: UUID(), name: $0.sent.name, place: $0.sent.place) }
        let id = addQuestion(text, way: way, files: sent)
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
        let answer = messages[answerIndex]
        let kept = messages.count
        #if DEBUG
        logger.notice("Kept an exchange: question \(questionID, privacy: .public)")
        logger.notice("Kept an exchange: answer \(answer.id, privacy: .public)")
        #endif
        logger.notice("Kept an exchange: \(answer.text.count, privacy: .public) answer characters")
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
        #if DEBUG
        logger.notice("A job's line was added to the chat: \(line.id, privacy: .public)")
        #endif
        logger.notice("The job's line has \(madeFiles.files.count, privacy: .public) files")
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
        let cleared = chatID
        chatID = UUID()
        let previous = saving
        saving = Task { [store, database, logger] in
            await previous?.value
            do {
                try await store.removeLeftovers()
                guard let database else {
                    logger.error("The saved chat could not be deleted: the chats store is not open")
                    return
                }
                try await database.delete(chat: cleared)
                logger.notice("The saved chat was deleted, and no set-aside file is left")
            } catch {
                logger.error("The saved chat could not be deleted: \(ChatStoreLog.code(of: error), privacy: .public)")
            }
        }
        logger.notice("The chat was cleared")
    }

    func saved() async {
        await saving?.value
    }

    // At Quit an answer may still be written or read aloud; it is kept as far as the chat shows it. A process ended
    // by a signal never comes here, so its running answer is not kept.
    func saveAnswerBeforeQuit() async {
        if hasUnwrittenAnswer {
            save()
            logger.notice("At quit, the answer as far as it was written was saved")
        }
        await saving?.value
    }

    // Failure lines are for this run only; they are never written. With no database, the chat lives for this run.
    private func save() {
        let kept = messages.filter { !$0.isFailureLine }
        hasUnwrittenAnswer = false
        guard let database else { return }
        let chat = chatID
        let previous = saving
        saving = Task { [logger] in
            await previous?.value
            do {
                try await database.write(kept, chat: chat)
            } catch {
                logger.error("The chat could not be saved: \(ChatStoreLog.code(of: error), privacy: .public)")
            }
        }
    }
}
