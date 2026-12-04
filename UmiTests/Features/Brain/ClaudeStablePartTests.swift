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

    private func askThreeOldQuestions(in conversation: Conversation) {
        for number in 1...3 {
            let question = conversation.addQuestion("Old question \(number)?", way: .typed)
            answer(question, "Old answer \(number).", conversation)
        }
    }

    private func answer(_ question: QuestionPlace, _ text: String, _ conversation: Conversation) {
        conversation.writeAnswer(text, to: question)
        conversation.endAnswer(to: question)
    }

    // The request for a question of a real chat: its exchanges come through QuestionContext, then the real builder.
    private func stablePart(of place: QuestionPlace, in conversation: Conversation) async throws -> Data {
        let context = await QuestionContext(
            for: place, conversation: conversation, files: files, jobs: [], board: board
        )
        var question = BrainQuestion(
            text: "What next?", chatID: place.chatID, memoryText: "Memory is off.", screenJPEG: Data([1, 2, 3]),
            screenWidth: 100, screenHeight: 100, earlierExchanges: context.earlierExchanges,
            previousChatExchanges: context.previousChatExchanges, boardBrief: nil, jobBrief: nil, modelBrief: nil,
            userMark: nil, givenFiles: [], asksForChatName: false
        )
        question.askedAt = later
        return try await sentBody(of: question).stablePart(withMarks: false)
    }

    private func sentBody(of question: BrainQuestion) async throws -> SentBody {
        let request = try await ClaudeAPIRequest.make(for: question, key: ClaudeAPIKey(value: "test"))
        return try SentBody(data: #require(request.urlRequest.httpBody))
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

private struct SentBody {
    let data: Data
    let tools: [[String: Any]]
    let system: [[String: Any]]
    let messages: [[String: Any]]

    init(data: Data) throws {
        self.data = data
        let body = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        tools = try #require(body["tools"] as? [[String: Any]])
        system = try #require(body["system"] as? [[String: Any]])
        messages = try #require(body["messages"] as? [[String: Any]])
    }

    // Raw bytes written with sorted keys: a body written in dictionary order differs from its own sorted form.
    var isSortedKeyEncoded: Bool {
        guard let object = try? JSONSerialization.jsonObject(with: data),
              let sorted = try? JSONSerialization.data(withJSONObject: object, options: .sortedKeys) else {
            return false
        }
        return sorted == data
    }

    // Everything before the new user turn, as sent.
    func stablePart(withMarks: Bool) throws -> Data {
        var bytes = Data()
        for var element in tools + system + messages.dropLast() {
            if !withMarks {
                element = Self.strippingMarks(element)
            }
            bytes.append(try JSONSerialization.data(withJSONObject: element, options: .sortedKeys))
            bytes.append(UInt8(ascii: "\n"))
        }
        return bytes
    }

    func expectMarks() {
        func marks(_ element: Any) -> Int {
            switch element {
            case let object as [String: Any]:
                (object["cache_control"] == nil ? 0 : 1) + object.values.reduce(0) { $0 + marks($1) }
            case let array as [Any]:
                array.reduce(0) { $0 + marks($1) }
            default:
                0
            }
        }
        #expect(marks(system[0]) == 1)
        #expect(marks(system[1]) == 1)
        #expect(system.count == 3 ? marks(system[2]) == 0 : true)
        let earlier = messages.dropLast()
        #expect(marks(earlier.last as Any) == 1)
        #expect(marks(Array(earlier.dropLast())) == 0)
        #expect(marks(messages.last as Any) == 0)
        #expect(marks(tools) == 0)
        #expect(marks(system) + marks(messages) <= 4)
    }

    private static func strippingMarks(_ element: [String: Any]) -> [String: Any] {
        var stripped = element
        stripped["cache_control"] = nil
        if let content = element["content"] as? [[String: Any]] {
            stripped["content"] = content.map(strippingMarks)
        }
        return stripped
    }
}
