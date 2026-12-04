import Foundation
import Testing
@testable import Umi

struct ClaudeStablePartTests {
    private let chatID = UUID()
    private let start = Date(timeIntervalSince1970: 1_800_000_000)
    private let later = Date(timeIntervalSince1970: 1_800_000_000 + 27 * 3600 + 7 * 60)
    private let files = GivenFiles()
    private let board: Board

    // Never the open chat, so the board draws out of sight and no window shows while the tests run.
    init() {
        let content = BoardContent()
        board = Board(content: content, window: BoardWindow(content: content)) { _ in false }
    }

    @Test func theRequestForTheNextQuestionStartsWithTheBytesOfTheStablePartBefore() async throws {
        let note = "Choosing a laptop."
        let first = try await sentBody(of: question(finishedExchanges: 2, note: note, carried: 3, asked: start))
        let second = try await sentBody(of: question(finishedExchanges: 3, note: note, carried: 3, asked: later))
        let firstPart = try first.stablePart(withMarks: false)
        let secondPart = try second.stablePart(withMarks: false)
        #expect(secondPart.starts(with: firstPart))
        #expect(secondPart.count > firstPart.count)
        #expect(try !#require(String(bytes: firstPart, encoding: .utf8)).contains("cache_control"))

        let other = try await sentBody(
            of: question(finishedExchanges: 3, memory: "A different memory.", carried: 3, asked: later)
        )
        #expect(try !other.stablePart(withMarks: false).starts(with: firstPart))

        for body in [first, second] {
            #expect(body.isSortedKeyEncoded)
            body.expectMarks()
        }
    }

    @Test func aChatTheThirtyMinuteRuleStartedKeepsItsCarriedExchangesAtTheStartOfTheStablePart() async throws {
        let folder = URL.temporaryDirectory.appending(path: "umi-stable-carried-\(UUID().uuidString)")
        let conversation = Conversation(store: ChatStore(folder: folder))
        await conversation.load()
        let oldChat = conversation.currentChatID
        askThreeOldQuestions(in: conversation)
        conversation.spokenQuestionStarted(inChat: oldChat, at: .now.addingTimeInterval(ChatGap.usualLength + 60))
        let (spoken, _) = conversation.addSpokenQuestion("New question 1?")
        let chat = spoken.chatID
        #expect(chat != oldChat)

        var parts: [Data] = []
        var place = spoken
        for number in 1...5 {
            parts.append(try await stablePart(of: place, in: conversation))
            guard number < 5 else { break }
            answer(place, "New answer \(number).", conversation)
            place = conversation.addQuestion("New question \(number + 1)?", way: .typed, inChat: chat)
        }

        for (before, after) in zip(parts, parts.dropFirst()) {
            #expect(after.starts(with: before))
            #expect(after.count > before.count)
        }
        let afterFourth = try #require(String(data: parts[4], encoding: .utf8))
        #expect(afterFourth.contains("Old question 1?") && afterFourth.contains("Old answer 3."))
        #expect(afterFourth.contains("New answer 4."))
        await conversation.saved()
        try FileManager.default.removeItem(at: folder)
    }

    @Test func aRelaunchKeepsTheStablePartOfTheChatIncludingItsCarriedExchanges() async throws {
        let folder = URL.temporaryDirectory.appending(path: "umi-stable-relaunch-\(UUID().uuidString)")
        let conversation = Conversation(store: ChatStore(folder: folder))
        await conversation.load()
        let oldChat = conversation.currentChatID
        askThreeOldQuestions(in: conversation)
        conversation.spokenQuestionStarted(inChat: oldChat, at: .now.addingTimeInterval(ChatGap.usualLength + 60))
        let (spoken, _) = conversation.addSpokenQuestion("New question 1?")
        answer(spoken, "New answer 1.", conversation)
        let second = conversation.addQuestion("New question 2?", way: .typed, inChat: spoken.chatID)
        let before = try await stablePart(of: second, in: conversation)
        answer(second, "New answer 2.", conversation)
        await conversation.saved()

        let relaunched = Conversation(store: ChatStore(folder: folder))
        await relaunched.load()
        #expect(relaunched.currentChatID == spoken.chatID)
        let third = relaunched.addQuestion("New question 3?", way: .typed)
        let after = try await stablePart(of: third, in: relaunched)

        #expect(after.starts(with: before))
        #expect(after.count > before.count)
        let text = try #require(String(data: after, encoding: .utf8))
        #expect(text.contains("Old question 3?") && text.contains("New answer 2."))
        await relaunched.saved()
        try FileManager.default.removeItem(at: folder)
    }

    @Test func aGivenFileIsSentOnceWhereItCameAndEveryFollowUpStartsWithItsBytes() async throws {
        let chat = try await askedWithTwoFiles()
        let second = chat.conversation.addQuestion("When does the ferry leave?", way: .typed, inChat: chat.first.chatID)
        let afterOne = try await sent(for: second, in: chat.conversation, asked: later.addingTimeInterval(86_400))

        let opening = chat.withFiles.newTurnFiles()
        #expect(opening.count == 2)
        #expect(opening.map(SentBody.hasMark) == [false, true])
        #expect(opening.compactMap { $0["text"] as? String } == Array(afterOne.texts(ofMessage: 2).prefix(2)))
        #expect(chat.withFiles.cache.marks == 4 && chat.withFiles.cache.filesAreInNewTurn)
        chat.withFiles.expectMarks(inNewTurn: 1)

        let firstStable = try chat.withFiles.stableBlocks(withMarks: false)
        let firstText = try #require(String(data: firstStable, encoding: .utf8))
        #expect(firstText.contains("Pier four opens at nine.") && firstText.contains("The ferry leaves at ten."))
        let secondStable = try afterOne.stableBlocks(withMarks: false)
        #expect(secondStable.starts(with: firstStable))
        #expect(secondStable.count > firstStable.count)
        #expect(!firstText.contains("cache_control"))

        let turn = afterOne.texts(ofMessage: 2)
        #expect(turn.count == 3)
        #expect(afterOne.texts(ofMessage: 0).allSatisfy { !$0.contains("Pier four opens") })
        #expect(turn[0].contains("Pier four opens at nine.") && turn[1].contains("The ferry leaves at ten."))
        #expect(turn[2].hasSuffix("Which pier opens first?"))
        #expect(afterOne.newTurnFiles().isEmpty)
        #expect(afterOne.texts(ofMessage: afterOne.messages.count - 1).allSatisfy { !$0.contains("Pier four opens") })
        #expect(afterOne.cache.marks == 3 && !afterOne.cache.filesAreInNewTurn)
        afterOne.expectMarks()

        var expectations = ClaudeCacheExpectations()
        #expect(expectations.judge(chat.withFiles.cache, started: Self.written).reason == "first question")
        let unchanged = expectations.judge(afterOne.cache, started: Self.read)
        #expect(unchanged.expected == 100 && !unchanged.isShort)
        await chat.conversation.saved()
        try FileManager.default.removeItem(at: chat.folder)
    }

    @Test func aFileChangedInPlaceIsSentAsItIsNowAndTheCacheIsRebuiltFromItsTurnOnce() async throws {
        let chat = try await askedWithTwoFiles()
        var expectations = ClaudeCacheExpectations()
        _ = expectations.judge(chat.withFiles.cache, started: Self.written)
        try "Pier five opens at nine.".write(to: chat.harbor, atomically: true, encoding: .utf8)
        let second = chat.conversation.addQuestion("And the pier?", way: .typed, inChat: chat.first.chatID)
        let afterChange = try await sent(for: second, in: chat.conversation)
        answerWithFiles(second, "Pier five.", chat.conversation)

        #expect(afterChange.texts(ofMessage: 2)[0].contains("Pier five opens at nine."))
        let changed = expectations.judge(afterChange.cache, started: Self.written)
        #expect(changed.expected == 0 && changed.reason == "given files in earlier turn 3 changed")
        let third = chat.conversation.addQuestion("Is it open?", way: .typed, inChat: chat.first.chatID)
        let afterThird = try await sent(for: third, in: chat.conversation)
        #expect(try afterThird.stableBlocks(withMarks: false).starts(with: afterChange.stableBlocks(withMarks: false)))
        #expect(expectations.judge(afterThird.cache, started: Self.read).expected == 100)
        await chat.conversation.saved()
        try FileManager.default.removeItem(at: chat.folder)
    }

    @Test func whenTheCutRemovesTheExchangeAFileCameWithItMovesToTheFrontOfWhatIsKept() async throws {
        func exchanges(_ count: Int) -> [Exchange] {
            (0..<count).map { number in
                Exchange(
                    question: "Q\(number)?", answer: "A\(number).", askedAt: start.addingTimeInterval(Double(number))
                )
            }
        }
        #expect(BrainWindow(carried: [], own: exchanges(39), filesCameWith: 5).filesExchange == 5)
        #expect(BrainWindow(carried: [], own: exchanges(40), filesCameWith: 25).filesExchange == 5)
        #expect(BrainWindow(carried: [], own: exchanges(40), filesCameWith: 5).filesExchange == 0)
        #expect(BrainWindow(carried: exchanges(3), own: exchanges(37), filesCameWith: 4).filesExchange == 0)
        #expect(BrainWindow(carried: exchanges(3), own: exchanges(37), filesCameWith: 30).filesExchange == 13)
        #expect(BrainWindow(carried: [], own: exchanges(45), filesCameWith: nil).filesExchange == 0)
        #expect(BrainWindow(carried: [], own: [], filesCameWith: nil).filesExchange == nil)

        let file = GivenFile(name: "Harbor notes.txt", kind: .plainText, content: .text("Pier four opens at nine."))
        func asked(keeping count: Int) -> BrainQuestion {
            BrainQuestion(
                text: "What next?", chatID: chatID, memoryText: "Memory is off.", screenJPEG: Data([1, 2, 3]),
                screenWidth: 100, screenHeight: 100, earlierExchanges: Array(exchanges(41)[20..<(20 + count)]),
                previousChatExchanges: [], boardBrief: nil, jobBrief: nil, modelBrief: nil, userMark: nil,
                givenFiles: [file], filesExchange: 0, asksForChatName: false
            )
        }
        let before = try await sentBody(of: asked(keeping: 20))
        let after = try await sentBody(of: asked(keeping: 21))

        #expect(before.texts(ofMessage: 0)[0].contains("Pier four opens at nine."))
        #expect(before.texts(ofMessage: 0).count == 2 && before.newTurnFiles().isEmpty)
        #expect(try after.stableBlocks(withMarks: false).starts(with: before.stableBlocks(withMarks: false)))
        before.expectMarks()
    }

    private func askThreeOldQuestions(in conversation: Conversation) {
        for number in 1...3 {
            let question = conversation.addQuestion("Old question \(number)?", way: .typed)
            answer(question, "Old answer \(number).", conversation)
        }
    }

    private static let written = ClaudeAPIUsage(["cache_creation_input_tokens": 100])
    private static let read = ClaudeAPIUsage(["cache_read_input_tokens": 100, "cache_creation_input_tokens": 20])

    // A fresh chat whose first question came with two made-up files, asked and answered.
    private func askedWithTwoFiles() async throws -> AskedChat {
        let folder = URL.temporaryDirectory.appending(path: "umi-stable-files-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let harbor = folder.appending(path: "Harbor notes.txt")
        let ferry = folder.appending(path: "Ferry times.txt")
        try "Pier four opens at nine.".write(to: harbor, atomically: true, encoding: .utf8)
        try "The ferry leaves at ten.".write(to: ferry, atomically: true, encoding: .utf8)
        let conversation = Conversation(store: ChatStore(folder: folder))
        await conversation.load()
        let warmUp = conversation.addQuestion("Is the harbor open today?", way: .typed)
        answer(warmUp, "Yes, it is open.", conversation)
        conversation.addWaitingFiles([.file(harbor), .file(ferry)])
        let (first, waiting) = conversation.addQuestionWithWaitingFiles(
            "Which pier opens first?", way: .typed, takingFiles: true
        )
        files.use(await files.read(waiting), for: first)
        let withFiles = try await sent(for: first, in: conversation)
        answerWithFiles(first, "Pier four.", conversation)
        return AskedChat(conversation: conversation, folder: folder, harbor: harbor, first: first, withFiles: withFiles)
    }

    private func answerWithFiles(_ question: QuestionPlace, _ text: String, _ conversation: Conversation) {
        conversation.writeAnswer(text, to: question)
        files.end(question, isAnswered: conversation.endAnswer(to: question))
    }

    private func answer(_ question: QuestionPlace, _ text: String, _ conversation: Conversation) {
        conversation.writeAnswer(text, to: question)
        conversation.endAnswer(to: question)
    }

    // The request for a question of a real chat: its exchanges and files come through QuestionContext, then the real
    // builder.
    private func stablePart(of place: QuestionPlace, in conversation: Conversation) async throws -> Data {
        try await sent(for: place, in: conversation).stablePart(withMarks: false)
    }

    private func sent(
        for place: QuestionPlace, in conversation: Conversation, asked: Date? = nil
    ) async throws -> SentBody {
        let context = await QuestionContext(
            for: place, conversation: conversation, files: files, jobs: [], board: board
        )
        var question = BrainQuestion(
            text: "What next?", chatID: place.chatID, memoryText: "Memory is off.", screenJPEG: Data([1, 2, 3]),
            screenWidth: 100, screenHeight: 100, earlierExchanges: context.earlierExchanges,
            previousChatExchanges: context.previousChatExchanges, boardBrief: nil, jobBrief: nil, modelBrief: nil,
            userMark: nil, givenFiles: context.files.map(\.file), filesExchange: context.filesExchange,
            asksForChatName: false
        )
        question.askedAt = asked ?? later
        return try await sentBody(of: question)
    }

    private func sentBody(of question: BrainQuestion) async throws -> SentBody {
        let request = try await ClaudeAPIRequest.make(for: question, key: ClaudeAPIKey(value: "test"))
        return try SentBody(data: #require(request.urlRequest.httpBody), cache: #require(request.cache))
    }

    private func question(
        finishedExchanges: Int, memory: String = "Memory is off.", note: String? = nil, carried: Int = 0, asked: Date
    ) -> BrainQuestion {
        func exchange(_ number: Int) -> Exchange {
            Exchange(
                question: "Question \(number)?", answer: "Answer \(number).",
                askedAt: start.addingTimeInterval(TimeInterval(number * 600))
            )
        }
        var question = BrainQuestion(
            text: "What next?",
            chatID: chatID,
            memoryText: memory,
            screenJPEG: Data([1, 2, 3]),
            screenWidth: 100,
            screenHeight: 100,
            earlierExchanges: (0..<finishedExchanges).map(exchange),
            previousChatExchanges: (0..<carried).map { exchange($0 - 10) },
            boardBrief: nil,
            jobBrief: nil,
            modelBrief: nil,
            userMark: nil,
            givenFiles: [],
            asksForChatName: false
        )
        question.chatNote = note
        question.askedAt = asked
        return question
    }
}
