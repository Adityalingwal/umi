import Foundation
import Testing
@testable import Umi

struct SavedDrawingsTests {
    @Test func deletingOrClearingAChatRemovesItsSavedDrawingsAndOnlyThose() async throws {
        let folder = URL.temporaryDirectory.appending(path: "umi-saved-drawings-\(UUID().uuidString)")
        let conversation = Conversation(store: ChatStore(folder: folder))
        await conversation.load()

        let chatA = conversation.currentChatID
        let drawingA = ChatDrawing(id: UUID(), title: "Pier map")
        draw(drawingA, answering: "Draw the piers.", in: conversation)
        conversation.startNewChat()
        let chatB = conversation.currentChatID
        let drawingB = ChatDrawing(id: UUID(), title: "Ferry map")
        draw(drawingB, answering: "Draw the ferry.", in: conversation)
        await conversation.saved()

        let fileA = file(of: drawingA, inChat: chatA, in: folder)
        let fileB = file(of: drawingB, inChat: chatB, in: folder)
        #expect(FileManager.default.fileExists(atPath: fileA.path))
        #expect(FileManager.default.fileExists(atPath: fileB.path))

        let afterQuit = Conversation(store: ChatStore(folder: folder))
        await afterQuit.load()
        #expect(afterQuit.drawings(inChat: chatB) == [drawingB])

        conversation.delete(chatA)
        await conversation.saved()
        #expect(!FileManager.default.fileExists(atPath: fileA.path))
        #expect(FileManager.default.fileExists(atPath: fileB.path))
        #expect(await conversation.drawingFile(drawingB.id, inChat: chatB) != nil)

        conversation.clear()
        await conversation.saved()
        #expect(!FileManager.default.fileExists(atPath: fileB.path))
        #expect(!FileManager.default.fileExists(atPath: folder.appending(path: "Chats").path))
        try FileManager.default.removeItem(at: folder)
    }

    private func draw(_ drawing: ChatDrawing, answering text: String, in conversation: Conversation) {
        let asked = conversation.addQuestion(text, way: .typed)
        conversation.writeAnswer("Here it is.", to: asked)
        #expect(conversation.keepDrawing(Data("<svg/>".utf8), as: drawing, underAnswerIn: asked.chatID))
        conversation.endAnswer(to: asked)
    }

    private func file(of drawing: ChatDrawing, inChat chatID: UUID, in folder: URL) -> URL {
        folder.appending(path: ChatStore.drawingPath(of: drawing.id, inChat: chatID))
    }
}
