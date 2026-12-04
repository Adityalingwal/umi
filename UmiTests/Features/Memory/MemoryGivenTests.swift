import Foundation
import Testing
@testable import Umi

struct MemoryGivenTests {
    @Test func aDeletedNoteIsNeverGivenToAQuestionOrAJobAndNothingIsGivenWhileMemoryIsOff() async throws {
        let suite = "umi-memory-test-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let folder = URL.temporaryDirectory.appending(path: "umi-memory-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = MemoryStore(defaults: defaults)
        await store.load(from: try await database(in: folder))
        _ = store.apply([
            .save(kind: .rule, text: "keeps answers brief"),
            .save(kind: .fact, text: "owns a violet bicycle"),
            .save(kind: .fact, text: "lives near a harbour")
        ])
        let deleted = try #require(store.notes.first { $0.text.contains("violet") })
        store.delete(deleted.id)
        await store.saved()

        // A store opened again from the file, as at the next launch.
        let reopened = MemoryStore(defaults: defaults)
        await reopened.load(from: try await database(in: folder))
        let given = given(by: reopened)
        #expect(given.question.contains("keeps answers brief"))
        #expect(given.question.contains("lives near a harbour"))
        #expect(given.job.contains("lives near a harbour"))
        #expect(!given.question.contains("violet"))
        #expect(!given.job.contains("violet"))

        reopened.isOn = false
        let off = self.given(by: reopened)
        for words in ["keeps answers brief", "lives near a harbour", "violet", "<memory>"] {
            #expect(!off.question.contains(words))
            #expect(!off.job.contains(words))
        }
    }

    @Test func aDeletedDeclinedOfferIsNeverGivenAndNoDeclinedOfferIsGivenWhileMemoryIsOff() async throws {
        let suite = "umi-memory-test-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let folder = URL.temporaryDirectory.appending(path: "umi-memory-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = MemoryStore(defaults: defaults)
        await store.load(from: try await database(in: folder))
        for words in ["plays a violet cello", "keeps a green kettle"] {
            store.decline(MemoryOffer(kind: .fact, text: words, replaced: nil, wasAsked: false))
        }
        let deleted = try #require(store.declined.first { $0.text.contains("cello") })
        store.deleteDeclined(deleted.id)
        await store.saved()

        let reopened = MemoryStore(defaults: defaults)
        await reopened.load(from: try await database(in: folder))
        let given = given(by: reopened)
        #expect(given.question.contains("keeps a green kettle"))
        #expect(!given.question.contains("cello"))
        #expect(!given.job.contains("kettle"))

        reopened.isOn = false
        let off = self.given(by: reopened)
        #expect(!off.question.contains("kettle"))
        #expect(!off.question.contains("<declined>"))
    }

    private func database(in folder: URL) async throws -> MemoryDatabase {
        try #require(await ChatStore(folder: folder).open().database?.memory)
    }

    // Everything one question carries to a brain, and everything a job is started with.
    private func given(by store: MemoryStore) -> (question: String, job: String) {
        let question = BrainQuestion(
            text: "What is the weather like?",
            chatID: UUID(),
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
        let first = JobInstructions.firstMessage(task: "Compare the two.", memory: store.jobText())
        let questionText = (question.contextTexts + question.closingLines).joined(separator: "\n")
        return (questionText, first)
    }
}
