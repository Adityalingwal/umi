import AppKit
import Foundation
import Testing
@testable import Umi

struct DrawingAnswerChunksTests {
    private static let answer = """
        {"drawing":"Two shapes"}
        <svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 900 600">
        <!-- <new-chat>Inside</new-chat> <chat-name>Inside</chat-name> -->
        <g data-step="1" data-say="First, a box."><rect x="10" y="10" width="80" height="40"/></g>
        <g data-step="2" data-say="Then, a circle."><circle cx="200" cy="50" r="30"/></g>
        </svg>
        <chat-name>Footer name</chat-name>
        """

    @Test func aDrawingAnswerReadsTheSameWhereverTheChunksBreak() async throws {
        let folder = URL.temporaryDirectory.appending(path: "umi-chunks-\(UUID().uuidString)")
        let jobs = Jobs(
            runner: ClaudeJobRunner(
                executable: ClaudeExecutable(fileManager: .default, onlyFolder: folder),
                environment: [:],
                jobsFolder: folder,
                claudeFolder: folder
            ),
            opener: JobFileOpener(workspace: .shared),
            records: JobRecords(folder: folder),
            memory: MemoryStore(defaults: .standard)
        )
        var seen = Set<String>()
        for size in 1...Self.answer.count {
            let content = BoardContent()
            let board = Board(content: content, window: BoardWindow(content: content)) { _ in false }
            let chatID = UUID()
            var reader = AnswerReader(
                voice: .silent(), pointing: nil, picture: ScreenPicture(jpegData: Data(), width: 1, height: 1),
                board: board, jobs: ChatJobs(jobs: jobs, chatID: chatID, told: []), filesForJob: [],
                mayAskForDocument: false, written: { _, _ in }
            )
            try await reader.read(Self.stream(of: Self.answer, in: size))
            board.reveal(sentences: .max)
            board.answerEnded()

            #expect(reader.arrivedText == "First, a box. Then, a circle.", "chunk size \(size)")
            #expect(reader.chatName == "Footer name", "chunk size \(size)")
            #expect(reader.newChatRequest == nil, "chunk size \(size)")
            seen.insert(try #require(board.brief(forChat: chatID)))
        }
        #expect(seen.count == 1)
        #expect(seen.first?.contains("<circle") == true)
    }

    private static func stream(of text: String, in size: Int) -> AsyncThrowingStream<String, any Error> {
        AsyncThrowingStream { continuation in
            var rest = Substring(text)
            while !rest.isEmpty {
                continuation.yield(String(rest.prefix(size)))
                rest = rest.dropFirst(size)
            }
            continuation.finish()
        }
    }
}
