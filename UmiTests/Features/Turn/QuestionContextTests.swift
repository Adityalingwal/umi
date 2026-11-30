import Foundation
import Testing
@testable import Umi

struct QuestionContextTests {
    @Test func aQuestionInOneChatCarriesNoEarlierExchangeFileOrJobOfAnotherChat() async throws {
        let folder = URL.temporaryDirectory.appending(path: "umi-question-context-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let notes = folder.appending(path: "Harbor notes.txt")
        try "Pier four opens at nine.".write(to: notes, atomically: true, encoding: .utf8)
        let conversation = Conversation(store: ChatStore(folder: folder))
        await conversation.load()
        let files = GivenFiles()

        let chatA = conversation.currentChatID
        conversation.addWaitingFiles([.file(notes)])
        let (asked, waiting) = conversation.addQuestionWithWaitingFiles(
            "Which pier opens first?", way: .typed, takingFiles: true
        )
        files.use(await files.read(waiting), for: asked)
        conversation.writeAnswer("Pier four, at nine.", to: asked)
        files.end(asked, isAnswered: conversation.endAnswer(to: asked))
        let job = Job(id: UUID(), name: "Piers", task: "List the piers.", startedAt: .now, chatID: chatA)

        conversation.startNewChat()
        let inB = conversation.addQuestion("How is the job going?", way: .typed)
        let contextB = QuestionContext(for: inB, conversation: conversation, files: files, jobs: [job])

        #expect(inB.chatID != chatA)
        #expect(contextB.earlierExchanges.isEmpty)
        #expect(contextB.files.isEmpty)
        #expect(contextB.job == nil)

        await conversation.open(chatA)
        let inA = conversation.addQuestion("And the second pier?", way: .typed)
        let contextA = QuestionContext(for: inA, conversation: conversation, files: files, jobs: [job])

        #expect(contextA.earlierExchanges.map(\.question) == ["Which pier opens first?"])
        #expect(contextA.files.map(\.file.name) == ["Harbor notes.txt"])
        #expect(contextA.job?.id == job.id)
        await conversation.saved()
        try FileManager.default.removeItem(at: folder)
    }
}
