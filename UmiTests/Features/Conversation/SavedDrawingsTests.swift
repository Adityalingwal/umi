import Foundation
import Testing
@testable import Umi

struct SavedDrawingsTests {
    @Test func deletingOrClearingAChatRemovesItsSavedDrawingsAndModelsAndOnlyThose() async throws {
        let folder = URL.temporaryDirectory.appending(path: "umi-saved-drawings-\(UUID().uuidString)")
        let conversation = Conversation(store: ChatStore(folder: folder))
        await conversation.load()

        let chatA = conversation.currentChatID
        let drawingA = ChatDrawing(id: UUID(), title: "Pier map")
        draw(drawingA, answering: "Draw the piers.", in: conversation)
        let modelA = ChatDrawing(id: UUID(), title: "Pier model", isModel: true)
        model(modelA, answering: "Show the piers in 3D.", in: conversation)
        conversation.startNewChat()
        let chatB = conversation.currentChatID
        let drawingB = ChatDrawing(id: UUID(), title: "Ferry map")
        draw(drawingB, answering: "Draw the ferry.", in: conversation)
        let modelB = ChatDrawing(id: UUID(), title: "Ferry model", isModel: true)
        model(modelB, answering: "Show the ferry in 3D.", in: conversation)
        await conversation.saved()

        let filesA = [file(of: drawingA, inChat: chatA, in: folder), file(of: modelA, inChat: chatA, in: folder)]
        let filesB = [file(of: drawingB, inChat: chatB, in: folder), file(of: modelB, inChat: chatB, in: folder)]
        for file in filesA + filesB {
            #expect(FileManager.default.fileExists(atPath: file.path))
        }

        let afterQuit = Conversation(store: ChatStore(folder: folder))
        await afterQuit.load()
        #expect(afterQuit.drawings(inChat: chatB) == [drawingB, modelB])
        #expect(afterQuit.models(inChat: chatB) == [modelB])

        conversation.delete(chatA)
        await conversation.saved()
        for file in filesA {
            #expect(!FileManager.default.fileExists(atPath: file.path))
        }
        for file in filesB {
            #expect(FileManager.default.fileExists(atPath: file.path))
        }
        #expect(await conversation.drawingFile(drawingB.id, inChat: chatB) != nil)
        #expect(await conversation.drawingFile(modelB.id, inChat: chatB, isModel: true) != nil)

        conversation.clear()
        await conversation.saved()
        for file in filesB {
            #expect(!FileManager.default.fileExists(atPath: file.path))
        }
        #expect(!FileManager.default.fileExists(atPath: folder.appending(path: "Chats").path))
        try FileManager.default.removeItem(at: folder)
    }

    private func draw(_ drawing: ChatDrawing, answering text: String, in conversation: Conversation) {
        let asked = conversation.addQuestion(text, way: .typed)
        conversation.writeAnswer("Here it is.", to: asked)
        #expect(conversation.keepDrawing(Data("<svg/>".utf8), as: drawing, underAnswerIn: asked.chatID))
        conversation.endAnswer(to: asked)
    }

    // The question that asked for the model is asked first, then another is asked and answered, as when the user keeps
    // talking while a model is built: the model still goes onto the answer to its own question.
    private func model(_ model: ChatDrawing, answering text: String, in conversation: Conversation) {
        let asked = conversation.addQuestion(text, way: .typed)
        conversation.writeAnswer("A 3D model takes a little time.", to: asked)
        conversation.endAnswer(to: asked)
        let later = conversation.addQuestion("What is two plus two?", way: .typed)
        conversation.writeAnswer("Four.", to: later)
        conversation.endAnswer(to: later)
        #expect(conversation.keepDrawing(
            Data("<html></html>".utf8), as: model, underAnswerIn: asked.chatID, toQuestion: asked.messageID
        ))
        let messages = conversation.messages
        let index = messages.firstIndex { $0.id == asked.messageID }
        #expect(index.map { messages[$0 + 1].drawing } == model)
        #expect(messages.last?.drawing == nil)
    }

    private func file(of drawing: ChatDrawing, inChat chatID: UUID, in folder: URL) -> URL {
        folder.appending(path: ChatStore.drawingPath(of: drawing.id, inChat: chatID, isModel: drawing.isModel))
    }
}
