import Foundation
import Testing
@testable import Umi

struct QuestionContextTests {
    private let files = GivenFiles()
    private let board: Board

    // Never the open chat, so the board draws out of sight and no window shows while the tests run.
    init() {
        let content = BoardContent()
        board = Board(content: content, window: BoardWindow(content: content)) { _ in false }
    }

    @Test func aQuestionInOneChatCarriesNoEarlierExchangeFileOrJobOfAnotherChat() async throws {
        let folder = URL.temporaryDirectory.appending(path: "umi-question-context-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let notes = folder.appending(path: "Harbor notes.txt")
        try "Pier four opens at nine.".write(to: notes, atomically: true, encoding: .utf8)
        let conversation = Conversation(store: ChatStore(folder: folder))
        await conversation.load()

        let chatA = conversation.currentChatID
        conversation.addWaitingFiles([.file(notes)])
        let (asked, waiting) = conversation.addQuestionWithWaitingFiles(
            "Which pier opens first?", way: .typed, takingFiles: true
        )
        files.use(await files.read(waiting), for: asked)
        conversation.writeAnswer("Pier four, at nine.", to: asked)
        files.end(asked, isAnswered: conversation.endAnswer(to: asked))
        let job = Job(id: UUID(), name: "Piers", task: "List the piers.", startedAt: .now, chatID: chatA)

        let inA = conversation.addQuestion("And the second pier?", way: .typed)
        let contextA = await gathered(for: inA, in: conversation, jobs: [job])

        #expect(contextA.earlierExchanges.map(\.question) == ["Which pier opens first?"])
        #expect(contextA.files.map(\.file.name) == ["Harbor notes.txt"])
        #expect(contextA.job?.id == job.id)

        conversation.startNewChat()
        let inB = conversation.addQuestion("How is the job going?", way: .typed)
        let contextB = await gathered(for: inB, in: conversation, jobs: [job])

        #expect(inB.chatID != chatA)
        #expect(contextB.earlierExchanges.isEmpty)
        #expect(contextB.files.isEmpty)
        #expect(contextB.job == nil)

        #expect(await conversation.open(chatA))
        conversation.spokenQuestionStarted(inChat: chatA, at: .now.addingTimeInterval(ChatGap.usualLength + 60))
        let (inC, _) = conversation.addSpokenQuestion("And the other one?")
        let contextC = await gathered(for: inC, in: conversation, jobs: [job])

        #expect(![chatA, inB.chatID].contains(inC.chatID))
        #expect(conversation.currentChatID == inC.chatID)
        #expect(contextC.previousChatExchanges.map(\.question) == ["Which pier opens first?"])
        #expect(contextC.earlierExchanges.isEmpty)
        #expect(contextC.files.isEmpty)
        #expect(contextC.job == nil)
        #expect(conversation.messages.map(\.text) == ["And the other one?"])

        let againInA = conversation.addQuestion("And the third pier?", way: .typed, inChat: chatA)
        let againInB = conversation.addQuestion("Is it done yet?", way: .typed, inChat: inB.chatID)
        let context = { await gathered(for: $0, in: conversation, jobs: [job]) }

        #expect(await context(againInA).previousChatExchanges.isEmpty)
        #expect(await context(againInB).previousChatExchanges.isEmpty)

        conversation.writeAnswer("The third pier opens at noon.", to: againInA)
        conversation.endAnswer(to: againInA)
        let laterInC = conversation.addQuestion("And when does it close?", way: .typed, inChat: inC.chatID)

        #expect(await context(laterInC).previousChatExchanges.map(\.question) == ["Which pier opens first?"])
        await conversation.saved()
        try FileManager.default.removeItem(at: folder)
    }

    @Test func aDrawingOfOneChatNeverReachesAnotherChatsQuestion() async throws {
        let folder = URL.temporaryDirectory.appending(path: "umi-question-drawing-\(UUID().uuidString)")
        let conversation = Conversation(store: ChatStore(folder: folder))
        await conversation.load()

        let chatA = conversation.currentChatID
        let asked = conversation.addQuestion("Draw the piers.", way: .typed)
        conversation.writeAnswer("Here are the piers.", to: asked)
        conversation.endAnswer(to: asked)
        try draw("Pier map", forChat: chatA)
        let inA = conversation.addQuestion("What does the map show?", way: .typed)

        #expect(await gathered(for: inA, in: conversation, jobs: []).boardBrief?.contains("Pier map") == true)

        conversation.startNewChat()
        let inB = conversation.addQuestion("What is on the board?", way: .typed)

        #expect(await gathered(for: inB, in: conversation, jobs: []).boardBrief == nil)

        try draw("Ferry map", forChat: inB.chatID)
        let againInA = conversation.addQuestion("Show the drawing again.", way: .typed, inChat: chatA)
        let briefInA = await gathered(for: againInA, in: conversation, jobs: []).boardBrief

        #expect(briefInA?.contains("Pier map") == true)
        #expect(briefInA?.contains("Ferry map") == false)
        await conversation.saved()
        try FileManager.default.removeItem(at: folder)
    }

    @Test func aNewChatsNoteAndItsFilesReachOnlyTheNewChat() async throws {
        let folder = URL.temporaryDirectory.appending(path: "umi-question-note-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let notes = folder.appending(path: "Harbor notes.txt")
        try "Pier four opens at nine.".write(to: notes, atomically: true, encoding: .utf8)
        let conversation = Conversation(store: ChatStore(folder: folder))
        await conversation.load()

        let chatA = conversation.currentChatID
        conversation.addWaitingFiles([.file(notes)])
        let (asked, waiting) = conversation.addQuestionWithWaitingFiles("Which pier?", way: .typed, takingFiles: true)
        files.use(await files.read(waiting), for: asked)
        answer(asked, with: "Pier four, at nine.", in: conversation)
        conversation.startNewChat()
        let inB = conversation.addQuestion("What is a good tea?", way: .typed)
        answer(inB, with: "Mint tea.", in: conversation)
        #expect(await conversation.open(chatA))
        let request = conversation.addQuestion("Take this to a new chat with the notes.", way: .typed)
        answer(request, with: "Started a new chat.", in: conversation)
        let note = NewChatRequest(note: "Choosing a pier.", fileNames: ["Harbor notes.txt"])

        #expect(conversation.startChat(askedIn: request, note))
        let inN = conversation.addQuestion("When does it open?", way: .typed)
        let contextN = await gathered(for: inN, in: conversation, jobs: [])

        #expect(![chatA, inB.chatID].contains(inN.chatID))
        #expect(contextN.note == "Choosing a pier.")
        #expect(contextN.files.map(\.file.name) == ["Harbor notes.txt"])
        #expect(contextN.earlierExchanges.isEmpty)
        #expect(contextN.previousChatExchanges.isEmpty)

        let againInA = conversation.addQuestion("And the second pier?", way: .typed, inChat: chatA)
        let againInB = conversation.addQuestion("And a green one?", way: .typed, inChat: inB.chatID)
        let contextB = await gathered(for: againInB, in: conversation, jobs: [])

        #expect(await gathered(for: againInA, in: conversation, jobs: []).note == nil)
        #expect(contextB.note == nil)
        #expect(contextB.files.isEmpty)

        answer(againInB, with: "Sencha.", in: conversation)
        let empty = conversation.addQuestion("Start an empty new chat.", way: .typed, inChat: inB.chatID)
        answer(empty, with: "New chat.", in: conversation)

        #expect(conversation.startChat(askedIn: empty, NewChatRequest(note: nil, fileNames: ["Harbor notes.txt"])))
        let inE = conversation.addQuestion("Anything here?", way: .typed)
        let contextE = await gathered(for: inE, in: conversation, jobs: [])

        #expect(![chatA, inN.chatID, inB.chatID].contains(inE.chatID))
        #expect(contextE.note == nil)
        #expect(contextE.files.isEmpty)
        #expect(contextE.earlierExchanges.isEmpty && contextE.previousChatExchanges.isEmpty)
        await conversation.saved()
        try FileManager.default.removeItem(at: folder)
    }

    private func answer(_ question: QuestionPlace, with text: String, in conversation: Conversation) {
        conversation.writeAnswer(text, to: question)
        files.end(question, isAnswered: conversation.endAnswer(to: question))
    }

    private func gathered(
        for question: QuestionPlace,
        in conversation: Conversation,
        jobs: [Job]
    ) async -> QuestionContext {
        await QuestionContext(for: question, conversation: conversation, files: files, jobs: jobs, board: board)
    }

    // The way an answer draws: a new drawing, one row read and shown, then the answer ends.
    private func draw(_ title: String, forChat chatID: UUID) throws {
        board.open(title, forChat: chatID)
        try board.add([BoardMark(
            id: "pier", kind: .box, originX: 40, originY: 40, width: nil, height: nil, label: "Pier four",
            startID: nil, endID: nil, subjectID: nil
        )], removing: [])
        board.endReading()
        board.reveal(sentences: 1)
        board.answerEnded()
    }
}
