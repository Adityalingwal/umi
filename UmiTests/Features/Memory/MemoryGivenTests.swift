import Foundation
import Testing
@testable import Umi

struct MemoryGivenTests {
    @Test func aDeletedNoteIsNeverGivenToAQuestionOrAJobAndNothingIsGivenWhileMemoryIsOff() throws {
        let suite = "umi-memory-test-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = MemoryStore(defaults: defaults)
        _ = store.apply([
            .save(kind: .rule, text: "keeps answers brief"),
            .save(kind: .fact, text: "owns a violet bicycle"),
            .save(kind: .fact, text: "lives near a harbour")
        ])
        let deleted = try #require(store.notes.first { $0.text.contains("violet") })
        store.delete(deleted.id)

        let given = given(by: store)
        #expect(given.question.contains("keeps answers brief"))
        #expect(given.question.contains("lives near a harbour"))
        #expect(given.job.contains("lives near a harbour"))
        #expect(!given.question.contains("violet"))
        #expect(!given.job.contains("violet"))

        store.isOn = false
        let off = self.given(by: store)
        for words in ["keeps answers brief", "lives near a harbour", "violet", "<memory>"] {
            #expect(!off.question.contains(words))
            #expect(!off.job.contains(words))
        }
    }

    // Everything one question carries to a brain, and everything a job is started with.
    private func given(by store: MemoryStore) -> (question: String, job: String) {
        let question = BrainQuestion(
            text: "What is the weather like?",
            memoryText: store.questionText(),
            screenJPEG: Data(),
            screenWidth: 100,
            screenHeight: 100,
            earlierExchanges: [],
            previousChatExchanges: [],
            boardBrief: nil,
            jobBrief: nil,
            modelBrief: nil,
            userMark: nil,
            givenFiles: [],
            asksForChatName: false
        )
        let launch = JobLaunch(
            executableURL: URL(filePath: "/tmp/umi-test/claude"),
            workFolder: URL(filePath: "/tmp/umi-test/Jobs/job/work"),
            jobID: UUID(),
            appEnvironment: [:],
            memory: store.jobText()
        )
        let questionText = (question.contextTexts + question.closingLines).joined(separator: "\n")
        return (questionText, launch.arguments.joined(separator: "\n"))
    }
}
