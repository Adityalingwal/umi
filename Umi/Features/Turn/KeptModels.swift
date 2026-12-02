import Foundation

// The 3D models a chat has kept, as an answer in that chat may use them: to change one, or to show one again. A kept
// page is data: it is read back from the chat's folder and goes through the same page reading as a new one.
struct KeptModels {
    let chatID: UUID
    // Oldest first.
    let models: [ChatDrawing]
    let conversation: Conversation

    init(chatID: UUID, conversation: Conversation) {
        self.chatID = chatID
        self.conversation = conversation
        models = conversation.models(inChat: chatID)
    }

    // The newest kept model with this title.
    func named(_ title: String) -> ChatDrawing? {
        models.last { Self.normalized($0.title) == Self.normalized(title) }
    }

    func page(of model: ChatDrawing) async -> ModelPage? {
        guard let file = await conversation.drawingFile(model.id, inChat: chatID, isModel: true),
              let text = String(data: file, encoding: .utf8) else { return nil }
        return ModelPage(text)
    }

    private static func normalized(_ title: String) -> String {
        title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }
}
