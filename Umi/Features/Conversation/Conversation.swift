import Foundation
import Observation
import OSLog

@Observable
final class Conversation {
    private(set) var currentChatID = UUID()
    // These are not private: archiving and deleting a chat (ChatKeeping.swift) and the next steps use them too.
    var drafts: ChatDrafts
    let nextStepSwitch = NextStepSwitch(defaults: .standard)
    @ObservationIgnored let shelf: ChatShelf
    @ObservationIgnored var chatsWithUnwrittenAnswers: Set<UUID> = []
    @ObservationIgnored let chatOpenings: AsyncStream<Void>
    @ObservationIgnored private let chatOpeningContinuation: AsyncStream<Void>.Continuation
    @ObservationIgnored private let answers: ChatAnswers
    @ObservationIgnored private var questionChats = QuestionChats()
    @ObservationIgnored private var gap: ChatGap
    // Each opening, "New chat" and Clear chat counts, so an opening that waits for its read never beats a later one.
    @ObservationIgnored private var navigations = 0
    @ObservationIgnored let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "Umi", category: "Conversation")

    init(store: ChatStore, newChatAfter gapLength: TimeInterval = ChatGap.usualLength) {
        shelf = ChatShelf(store: store, logger: logger)
        answers = ChatAnswers(shelf: shelf)
        gap = ChatGap(length: gapLength, logger: logger)
        drafts = ChatDrafts(logger: logger)
        (chatOpenings, chatOpeningContinuation) = AsyncStream.makeStream(of: Void.self)
    }

    // The current chat's messages, which the notch and the window show.
    var messages: [ChatMessage] {
        shelf.messages(of: currentChatID) ?? []
    }

    var waitingFiles: [WaitingFile] {
        drafts.files.files(of: currentChatID)
    }

    // The field shows the current chat's half-typed text and writes into it.
    var draft: String {
        get { drafts.text(of: currentChatID) }
        set { drafts.setText(newValue, of: currentChatID) }
    }

    var chats: [ChatSummary] {
        shelf.summaries(alsoListing: currentChatID)
    }

    // Only the chat's own exchanges, each with the time its question was asked.
    func exchanges(inChat chatID: UUID) -> [Exchange] {
        Exchange.latest(in: shelf.messages(of: chatID) ?? [])
    }

    // Only a chat the 30-minute rule started is told the last exchanges of the chat it started after, while it has
    // fewer than that many of its own; nothing is carried from an archived chat.
    func previousChatExchanges(forChat chatID: UUID) -> [Exchange] {
        gap.carriedExchanges(into: chatID, ownCount: exchanges(inChat: chatID).count) { [shelf] in
            shelf.marks(of: $0).isArchived ? nil : shelf.messages(of: $0)
        }
    }

    // Runs once, before any question is taken, so no save can replace a chat before it is read.
    func load() async {
        guard let current = await shelf.load() else {
            shelf.start(currentChatID)
            shelf.recordCurrent(currentChatID)
            return
        }
        questionChats.loaded(replacing: currentChatID, with: current.id)
        drafts.move(from: currentChatID, to: current.id)
        currentChatID = current.id
    }

    // The answer still running in another chat goes on, and lands there.
    // True when this opening made the chat current.
    // Opening the chat that is already current counts as activity in it.
    @discardableResult
    func open(_ chatID: UUID) async -> Bool {
        navigations += 1
        let navigation = navigations
        guard chatID != currentChatID else {
            gap.noteActivity(in: chatID)
            return false
        }
        guard await shelf.read(chatID), navigation == navigations, chatID != currentChatID else { return false }
        makeCurrent(chatID)
        logger.notice("Another chat was opened: \(self.messages.count, privacy: .public) messages")
        return true
    }

    // A chat that leaves the list (archived or deleted) is replaced even if it looks empty, so a new id is always made.
    func startNewChat(replacingCurrent: Bool = false) {
        navigations += 1
        guard replacingCurrent || !messages.isEmpty else {
            logger.notice("The current chat is still empty, so no second empty chat was made")
            return
        }
        let chatID = UUID()
        shelf.start(chatID)
        makeCurrent(chatID)
        logger.notice("A new empty chat is current")
    }

    // Giving a file counts as activity, so a spoken question about it stays in this chat with it.
    func addWaitingFiles(_ sources: [WaitingFile.Source]) {
        guard !sources.isEmpty else { return }
        gap.noteActivity(in: currentChatID)
        drafts.files.add(sources, to: currentChatID)
    }

    func removeWaitingFile(_ id: WaitingFile.ID) {
        drafts.files.remove(id, from: currentChatID)
    }

    // The 30-minute rule is judged at key-down, as the chat is; the new chat is made only when the words arrive, so a
    // silent hold or Esc leaves none behind.
    func spokenQuestionStarted(inChat chatID: UUID, at keyDown: Date) {
        let askedChat = questionChats.chat(askedIn: chatID)
        let messages = shelf.messages(of: askedChat) ?? []
        let startsNewChat = gap.startsNewChat(from: askedChat, messages: messages, at: keyDown)
        questionChats.spokenQuestionStarted(in: chatID, startingNewChat: startsNewChat)
    }

    func addSpokenQuestion(_ text: String) -> (place: QuestionPlace, files: [WaitingFile]) {
        var chatID = questionChats.spokenQuestionChat
        if questionChats.spokenQuestionStartsNewChat, let previousChat = chatID,
           shelf.messages(of: previousChat) != nil {
            chatID = startChat(after: previousChat)
        }
        return addQuestionWithWaitingFiles(text, way: .spoken, takingFiles: true, inChat: chatID)
    }

    // Nil when Clear chat deleted the chat the question was sent in before the turn took it.
    func chatForTypedQuestion(sentIn sentChat: UUID) -> UUID? {
        let chatID = questionChats.chat(askedIn: sentChat)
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
    // empty), to the current chat. A question takes the files waiting in its own chat.
    func addQuestionWithWaitingFiles(
        _ text: String,
        way: ChatMessage.Way,
        takingFiles: Bool,
        inChat askedChat: UUID? = nil
    ) -> (place: QuestionPlace, files: [WaitingFile]) {
        let chatID = askedChat.flatMap { shelf.messages(of: $0) == nil ? nil : $0 } ?? currentChatID
        let files = takingFiles ? drafts.files.takeAll(from: chatID) : []
        let place = addQuestion(text, way: way, files: files.map { shelf.send($0, inChat: chatID) }, inChat: chatID)
        drafts.files.hold(files, for: place.messageID, inChat: chatID)
        return (place, files)
    }

    // A later question in the chat reads these again from where they are; a pasted picture from its chat's folder.
    func followUpFiles(for question: QuestionPlace) -> [SentFile.Source] {
        shelf.followUpFiles(for: question)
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
        drafts.nextSteps.remove(fromChat: place.chatID)
        shelf.add(question, to: place.chatID)
        gap.noteActivity(in: place.chatID)
        save(place.chatID)
        return place
    }

    func writeAnswer(_ text: String, sources: [AnswerSource] = [], to question: QuestionPlace) {
        if answers.write(text, sources: sources, to: question) {
            chatsWithUnwrittenAnswers.insert(question.chatID)
        }
    }

    func addFailureLine(_ line: String, under question: QuestionPlace) {
        answers.addFailureLine(line, under: question)
        logger.notice("A failure line shows under the typed question, for this run only")
    }

    // True when the question got an answer and is kept; otherwise its files wait again for the next question.
    @discardableResult
    func endAnswer(to question: QuestionPlace) -> Bool {
        let chatID = question.chatID
        let ending = answers.end(question)
        drafts.files.end(question.messageID, givingBack: ending.isUnanswered)
        switch ending {
        case .questionGone:
            return false
        case .noAnswer:
            save(chatID)
            logger.notice("No answer text arrived, so the exchange was not kept")
            dropIfTried(chatID)
            return false
        case .failureLine:
            dropIfTried(chatID)
            return false
        case let .kept(answer, messageCount):
            save(chatID)
            gap.kept(chatID)
            ChatStoreLog(logger: logger).kept(question, answer: answer, messageCount: messageCount)
            return true
        }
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
        shelf.add(line, to: chatID)
        gap.noteActivity(in: chatID)
        save(chatID)
        #if DEBUG
        logger.notice("A job's line was added to chat \(chatID, privacy: .public): \(line.id, privacy: .public)")
        #endif
        logger.notice("The job's line has \(madeFiles.files.count, privacy: .public) files")
    }

    // Every chat is deleted, and an empty chat is current.
    func clear() {
        drafts.clear()
        chatsWithUnwrittenAnswers.removeAll()
        questionChats.cleared()
        gap.clear()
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

    // A chat made current is opened or started, which counts as activity in it. An empty chat that is left goes, with
    // its waiting files and half-typed text.
    private func makeCurrent(_ chatID: UUID, isActivity: Bool = true) {
        if shelf.putAwayIfEmpty(currentChatID) { drafts.forget(currentChatID) }
        currentChatID = chatID
        if isActivity {
            gap.noteActivity(in: chatID)
        }
        shelf.recordCurrent(chatID)
        chatOpeningContinuation.yield()
    }

    // The chat it started after gives it nothing but its last exchanges: no waiting file is taken along.
    private func startChat(after previousChat: UUID) -> UUID {
        navigations += 1
        let chatID = UUID()
        shelf.start(chatID)
        gap.started(chatID, after: previousChat, atNavigation: navigations)
        makeCurrent(chatID)
        return chatID
    }

    // A hold already started in the dropped chat is judged again against the chat before it.
    private func dropIfTried(_ chatID: UUID) {
        guard chatID == currentChatID, shelf.messages(of: chatID)?.isEmpty == true,
              let previousChat = gap.dropTried(chatID, atNavigation: navigations),
              shelf.messages(of: previousChat) != nil else { return }
        makeCurrent(previousChat, isActivity: false)
        if questionChats.spokenQuestionChat == chatID {
            spokenQuestionStarted(inChat: previousChat, at: .now)
        }
    }

    private func save(_ chatID: UUID) {
        chatsWithUnwrittenAnswers.remove(chatID)
        shelf.save(chatID)
    }
}

// In its own extension, so the class's body stays within SwiftLint's length limit.
extension Conversation {
    var naming: ChatNaming {
        ChatNaming(shelf: shelf, log: ChatStoreLog(logger: logger))
    }

    var searching: ChatSearching {
        ChatSearching(shelf: shelf)
    }

    // Only the note the chat itself started from.
    func note(ofChat chatID: UUID) -> String? {
        shelf.messages(of: chatID)?.first?.note?.text
    }

    // Once an answer that asked for a new chat kept its exchange in the chat it was asked in, the request stays there
    // and the new chat, current now, holds only the note and the files it took along: nothing else of that chat, not
    // even the 30-minute rule's carried exchanges. A chat that held nothing before the request is already the new
    // chat: no second one is made. When the 30-minute rule started it for this very request, the request goes back to
    // the chat it started after, which gives the files; otherwise the request is not kept. True when the request
    // stays in the chat it was asked in.
    func startChat(askedIn question: QuestionPlace, _ request: NewChatRequest) -> Bool {
        guard let messages = shelf.messages(of: question.chatID),
              let index = messages.firstIndex(where: { $0.id == question.messageID }),
              index + 1 < messages.endIndex else { return true }
        let exchange = [messages[index], messages[index + 1]]
        let isSecondChat = messages[..<index].contains { !$0.isFailureLine }
        let source = isSecondChat ? question.chatID : gap.chat(startedBefore: question.chatID).flatMap { chat in
            shelf.messages(of: chat) == nil ? nil : chat
        }
        let chatID = isSecondChat ? UUID() : question.chatID
        let offered = exchange[0].files.isEmpty
            ? source.map { offeredFiles(inChat: $0, before: question) } ?? []
            : exchange[0].files
        let (files, unclear) = request.files(offered: offered)
        let notedFiles = shelf.takeAlong(files, toChat: chatID)
        if isSecondChat {
            navigations += 1
            shelf.start(chatID)
        } else {
            putBack(exchange, from: chatID, into: source)
        }
        if let note = request.note {
            let noteMessage = ChatMessage(
                id: UUID(), author: .umi, text: "", time: .now, way: exchange[0].way, isFailureLine: false,
                files: notedFiles, note: ChatNote(id: UUID(), text: note)
            )
            shelf.add(noteMessage, to: chatID)
        }
        if chatID != currentChatID {
            makeCurrent(chatID)
        }
        questionChats.moveSpokenQuestion(from: question.chatID, to: chatID)
        save(chatID)
        let wentBack = source != nil && !isSecondChat
        ChatStoreLog(logger: logger).startedChat(
            chatID, from: question, request: request, files: (files.count, unclear), wentBack: wentBack
        )
        return isSecondChat
    }

    // The files the request was asked with: those of the newest answered question with files in the chat, or its note.
    private func offeredFiles(inChat chatID: UUID, before question: QuestionPlace) -> [SentFile] {
        let messages = shelf.messages(of: chatID) ?? []
        guard chatID == question.chatID else { return FollowUpFiles.latest(in: messages) }
        return FollowUpFiles.files(before: question.messageID, in: messages)
    }

    // The request is taken out of the chat that is now the new chat: back into the chat it was meant for, or not kept.
    // Saved out of the new chat first: a message's id is kept in one chat's rows only.
    private func putBack(_ exchange: [ChatMessage], from chatID: UUID, into source: UUID?) {
        shelf.change(chatID) { $0.removeAll { message in exchange.contains { $0.id == message.id } } }
        save(chatID)
        gap.stopCarrying(into: chatID)
        guard let source else {
            shelf.removeKeptPictures(at: exchange.flatMap(\.files).compactMap(\.keptPicture))
            return
        }
        shelf.change(source) { $0.append(contentsOf: exchange) }
        save(source)
    }
}
