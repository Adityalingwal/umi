import Foundation
import Testing
@testable import Umi

struct ClaudeStablePartTests {
    private let chatID = UUID()
    private let start = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func theRequestForTheNextQuestionStartsWithTheBytesOfTheStablePartBefore() async throws {
        let first = question(finishedExchanges: 2)
        let second = question(finishedExchanges: 3)
        let firstPart = try ClaudeStablePart(for: first).bytes(withMarks: false)
        let secondPart = try ClaudeStablePart(for: second).bytes(withMarks: false)
        #expect(secondPart.starts(with: firstPart))
        #expect(secondPart.count > firstPart.count)
        #expect(try !#require(String(bytes: firstPart, encoding: .utf8)).contains("cache_control"))

        let withNote = question(finishedExchanges: 2, note: "Choosing a laptop.", carried: 3)
        let withNoteLater = question(finishedExchanges: 3, note: "Choosing a laptop.", carried: 3)
        #expect(try ClaudeStablePart(for: withNoteLater).bytes(withMarks: false)
            .starts(with: ClaudeStablePart(for: withNote).bytes(withMarks: false)))

        let memoryChanged = question(finishedExchanges: 3, memory: "A different memory.")
        #expect(try !ClaudeStablePart(for: memoryChanged).bytes(withMarks: false).starts(with: firstPart))

        // What is sent is what was compared: the real request holds the stable part, then one new turn.
        let part = ClaudeStablePart(for: second)
        let request = try await ClaudeAPIRequest.make(for: second, key: ClaudeAPIKey(value: "test"))
        let data = try #require(request.urlRequest.httpBody)
        let body = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        let tools = try #require(body["tools"] as? [[String: Any]])
        let system = try #require(body["system"] as? [[String: Any]])
        let messages = try #require(body["messages"] as? [[String: Any]])
        let sent = tools + system + messages.dropLast()
        let expectedParts = part.elements(withMarks: true)
        #expect(try sent.map(ClaudeStablePart.serialized) == expectedParts.map(ClaudeStablePart.serialized))
        #expect(messages.last?["role"] as? String == "user")
        #expect(part.marks == 3)
    }

    private func question(
        finishedExchanges: Int, memory: String = "Memory is off.", note: String? = nil, carried: Int = 0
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
        return question
    }
}
