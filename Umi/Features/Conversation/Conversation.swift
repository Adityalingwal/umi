import Foundation
import Observation
import OSLog

@Observable
final class Conversation {
    private(set) var currentChatID = UUID()
    private(set) var waitingFiles: [WaitingFile] = []
    @ObservationIgnored let chatOpenings: AsyncStream<Void>
    @ObservationIgnored private let chatOpeningContinuation: AsyncStream<Void>.Continuation
    @ObservationIgnored private let shelf: ChatShelf
    @ObservationIgnored private var chatsWithUnwrittenAnswers: Set<UUID> = []
    @ObservationIgnored private var questionChats = QuestionChats()
    // Each opening, "New chat" and Clear chat counts, so an opening that waits for its read never beats a later one.
    @ObservationIgnored private var navigations = 0
    // A question's files until its answer is kept, so a question that gets no answer can give them back.
    @ObservationIgnored private var unansweredFiles: [ChatMessage.ID: [WaitingFile]] = [:]
    @ObservationIgnored private let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "Umi",
        category: "Conversation"
    )

    init(store: ChatStore) {
        shelf = ChatShelf(store: store, logger: logger)
        (chatOpenings, chatOpeningContinuation) = AsyncStream.makeStream(of: Void.self)
    }

    // The current chat's messages, which the notch and the window show.
    var messages: [ChatMessage] {
        shelf.messages(of: currentChatID) ?? []
    }

    var chats: [ChatSummary] {
        shelf.summaries(alsoListing: currentChatID)
    }

    // Only the chat's own exchanges, each with the time its question was asked.
    func exchanges(inChat chatID: UUID) -> [Exchange] {
        Exchange.latest(in: shelf.messages(of: chatID) ?? [])
    }

    // Runs once, before any question is taken, so no save can replace a chat before it is read.
    func load() async {
        guard let current = await shelf.load() else {
            shelf.start(currentChatID)
            shelf.recordCurrent(currentChatID)
            return
        }
        questionChats.loaded(replacing: currentChatID)
        currentChatID = current.id
    }

    // The answer still running in another chat goes on, and lands there.
    // True when this opening made the chat current.
    @discardableResult
    func open(_ chatID: UUID) async -> Bool {
        navigations += 1
        let navigation = navigations
        guard chatID != currentChatID, await shelf.read(chatID), navigation == navigations,
              chatID != currentChatID else { return false }
        makeCurrent(chatID)
        logger.notice("Another chat was opened: \(self.messages.count, privacy: .public) messages")
        return true
    }

    func startNewChat() {
        navigations += 1
        guard !messages.isEmpty else {
            logger.notice("The current chat is still empty, so no second empty chat was made")
            return
        }
        let chatID = UUID()
        shelf.start(chatID)
        makeCurrent(chatID)
        logger.notice("A new empty chat is current")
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

    func spokenQuestionStarted(inChat chatID: UUID) {
        questionChats.spokenQuestionStarted(in: chatID)
    }

    func addSpokenQuestion(_ text: String) -> (place: QuestionPlace, files: [WaitingFile]) {
        addQuestionWithWaitingFiles(text, way: .spoken, takingFiles: true, inChat: questionChats.spokenQuestionChat)
    }

    // Nil when Clear chat deleted the chat the question was sent in before the turn took it.
    func chatForTypedQuestion(sentIn sentChat: UUID) -> UUID? {
        let chatID = questionChats.typedQuestionChat(sentIn: sentChat, current: currentChatID)
        guard shelf.messages(of: chatID) != nil else {
            logger.notice("A typed question's chat was cleared before it was asked, so it was not asked")
            return nil
        }
        return chatID
    }

    func addTypedQuestion(
        _ text: String,
        inChat chatID: UUID,
        takingFiles: Bool
    ) -> (place: QuestionPlace, files: [WaitingFile]) {
        addQuestionWithWaitingFiles(text, way: .typed, takingFiles: takingFiles, inChat: chatID)
    }

    // The waiting files are taken only with a question's words, so a silent hold or Esc leaves them waiting. Each
    // file a question takes gets an id of its own: a file given back after a failed question may be sent again.
    // A spoken question goes to the chat current at key-down; when that chat is gone (cleared, or left while still
    // empty), to the current chat. The waiting files belong to the current chat, so only a question there takes them.
    func addQuestionWithWaitingFiles(
        _ text: String,
        way: ChatMessage.Way,
        takingFiles: Bool,
        inChat askedChat: UUID? = nil
    ) -> (place: QuestionPlace, files: [WaitingFile]) {
        let chatID = askedChat.flatMap { shelf.messages(of: $0) == nil ? nil : $0 } ?? currentChatID
        let files = takingFiles && chatID == currentChatID ? waitingFiles : []
        waitingFiles.removeAll { file in files.contains { $0.id == file.id } }
        let sent = files.map { SentFile(id: UUID(), name: $0.sent.name, place: $0.sent.place) }
        let place = addQuestion(text, way: way, files: sent, inChat: chatID)
        if !files.isEmpty {
            unansweredFiles[place.messageID] = files
        }
        return (place, files)
    }

    // A question goes to the current chat, or to the chat given, which stays its chat whatever is opened while it is
    // answered.
    func addQuestion(
        _ text: String,
        way: ChatMessage.Way,
        files: [SentFile] = [],
        inChat chatID: UUID? = nil
    ) -> QuestionPlace {
        let question = ChatMessage(
            id: UUID(), author: .user, text: text, time: .now, way: way, isFailureLine: false, files: files
        )
        let place = QuestionPlace(chatID: chatID ?? currentChatID, messageID: question.id)
        shelf.change(place.chatID) { $0.append(question) }
        save(place.chatID)
        return place
    }

    func writeAnswer(_ text: String, sources: [AnswerSource] = [], to question: QuestionPlace) {
        let answer = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !answer.isEmpty, let index = index(of: question) else { return }
        var isWritten = false
        shelf.change(question.chatID) { messages in
            let answerIndex = index + 1
            if answerIndex < messages.endIndex, messages[answerIndex].isAnswer {
                guard messages[answerIndex].text != answer || messages[answerIndex].sources != sources else { return }
                messages[answerIndex].text = answer
                messages[answerIndex].sources = sources
            } else {
                messages.insert(ChatMessage(
                    id: UUID(), author: .umi, text: answer, time: .now, way: messages[index].way, isFailureLine: false,
                    files: [], sources: sources
                ), at: answerIndex)
            }
            isWritten = true
        }
        if isWritten {
            chatsWithUnwrittenAnswers.insert(question.chatID)
        }
    }

    func addFailureLine(_ line: String, under question: QuestionPlace) {
        guard let index = index(of: question) else { return }
        shelf.change(question.chatID) { messages in
            var lineIndex = index + 1
            if lineIndex < messages.endIndex, messages[lineIndex].author == .umi, messages[lineIndex].madeFiles == nil {
                lineIndex += 1
            }
            messages.insert(ChatMessage(
                id: UUID(), author: .umi, text: line, time: .now, way: .typed, isFailureLine: true, files: []
            ), at: lineIndex)
        }
        logger.notice("A failure line shows under the typed question, for this run only")
    }

    // An answer the user sees, not a failure line; it is kept when the question ends.
    func hasAnswer(to question: QuestionPlace) -> Bool {
        guard let index = index(of: question), let messages = shelf.messages(of: question.chatID) else { return false }
        return index + 1 < messages.endIndex && messages[index + 1].isAnswer
    }

    // True when the question got an answer and is kept; otherwise its files wait again for the next question.
    @discardableResult
    func endAnswer(to question: QuestionPlace) -> Bool {
        let files = unansweredFiles.removeValue(forKey: question.messageID) ?? []
        let chatID = question.chatID
        guard let index = index(of: question), let messages = shelf.messages(of: chatID) else { return false }
        guard index + 1 < messages.endIndex, messages[index + 1].author == .umi,
              messages[index + 1].madeFiles == nil else {
            shelf.change(chatID) { $0.remove(at: index) }
            save(chatID)
            logger.notice("No answer text arrived, so the exchange was not kept")
            giveBack(files, from: chatID)
            return false
        }
        let answer = messages[index + 1]
        guard !answer.isFailureLine else {
            giveBack(files, from: chatID)
            return false
        }
        save(chatID)
        #if DEBUG
        logger.notice("Kept an exchange in chat \(chatID, privacy: .public)")
        logger.notice("Kept an exchange: question \(question.messageID, privacy: .public)")
        logger.notice("Kept an exchange: answer \(answer.id, privacy: .public)")
        #endif
        logger.notice("Kept an exchange: \(answer.text.count, privacy: .public) answer characters")
        logger.notice("The chat holds \(messages.count, privacy: .public) messages")
        return true
    }

    // A job's line goes to the chat the job was started from, after whatever that chat holds then; a question still
    // being answered there gets its answer right under it, above this line.
    func addJobLine(_ text: String, madeFiles: MadeFiles, toChat chatID: UUID?) {
        guard let chatID else {
            logger.notice("The job belongs to no chat, so its line lands in none")
            return
        }
        guard shelf.messages(of: chatID) != nil else {
            logger.notice("The job's chat is no longer kept, so its line lands in none")
            return
        }
        let line = ChatMessage(
            id: UUID(), author: .umi, text: text, time: .now, way: .spoken, isFailureLine: false, files: [],
            madeFiles: madeFiles
        )
        shelf.change(chatID) { $0.append(line) }
        save(chatID)
        #if DEBUG
        logger.notice("A job's line was added to chat \(chatID, privacy: .public): \(line.id, privacy: .public)")
        #endif
        logger.notice("The job's line has \(madeFiles.files.count, privacy: .public) files")
    }

    // Every chat is deleted, and an empty chat is current.
    func clear() {
        waitingFiles.removeAll()
        unansweredFiles.removeAll()
        chatsWithUnwrittenAnswers.removeAll()
        questionChats.cleared()
        navigations += 1
        let chatID = UUID()
        currentChatID = chatID
        shelf.deleteAll(makingCurrent: chatID)
        logger.notice("Every chat was cleared; an empty chat is current")
    }

    func saved() async {
        await shelf.saved()
    }

    // At Quit an answer may still be written or read aloud, in any chat; it is kept as far as the chat shows it. A
    // process ended by a signal never comes here, so its running answer is not kept.
    func saveAnswerBeforeQuit() async {
        for chatID in chatsWithUnwrittenAnswers {
            save(chatID)
            logger.notice("At quit, the answer as far as it was written was saved")
        }
        await shelf.saved()
    }

    private func index(of question: QuestionPlace) -> Int? {
        shelf.messages(of: question.chatID)?.firstIndex { $0.id == question.messageID }
    }

    // Until each chat keeps its own files, the files waiting for the next question are left with the chat.
    private func makeCurrent(_ chatID: UUID) {
        shelf.putAwayIfEmpty(currentChatID)
        currentChatID = chatID
        if !waitingFiles.isEmpty {
            waitingFiles.removeAll()
            logger.notice("The waiting files were left with the chat that was left")
        }
        shelf.recordCurrent(chatID)
        chatOpeningContinuation.yield()
    }

    // Files go back only to the chat that is open; a chat that was left forgets them.
    private func giveBack(_ files: [WaitingFile], from chatID: UUID) {
        guard !files.isEmpty else { return }
        guard chatID == currentChatID else {
            logger.notice("The question got no answer in a chat that was left, so its files are forgotten")
            return
        }
        waitingFiles = files + waitingFiles
        logger.notice("The question got no answer, so its files wait again: \(files.count, privacy: .public)")
    }

    private func save(_ chatID: UUID) {
        chatsWithUnwrittenAnswers.remove(chatID)
        shelf.save(chatID)
    }
}
