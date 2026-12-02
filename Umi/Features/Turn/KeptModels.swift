import Foundation

// The 3D models a chat has kept, and the one on the board when another chat keeps it, as an answer in that chat may use
// them: to change one, or to show one again. A kept page is data: it is read back from its own chat's folder and goes
// through the same page reading as a new one.
struct KeptModels {
    let chatID: UUID
    // Oldest first.
    let models: [ChatDrawing]
    // The model on the board, kept in another chat; only while that chat still keeps it.
    let onBoard: ShownModel?
    let conversation: Conversation

    init(chatID: UUID, conversation: Conversation, board: Board) {
        self.chatID = chatID
        self.conversation = conversation
        models = conversation.models(inChat: chatID)
        onBoard = Self.shown(on: board, notIn: chatID, conversation: conversation)
    }

    // The model on the board that this chat does not keep itself, when its own chat still keeps it.
    static func shown(on board: Board, notIn chatID: UUID, conversation: Conversation) -> ShownModel? {
        guard let shown = board.shownModel, shown.chatID != chatID,
              conversation.models(inChat: shown.chatID).contains(shown.model) else { return nil }
        return shown
    }

    // The newest kept model of this chat with this title, else the model on the board.
    func named(_ title: String) -> ChatDrawing? {
        let matches = { (model: ChatDrawing) in Self.normalized(model.title) == Self.normalized(title) }
        return models.last(where: matches) ?? onBoard.map(\.model).flatMap { matches($0) ? $0 : nil }
    }

    // The chat whose folder holds the model's page.
    func source(of model: ChatDrawing) -> UUID {
        onBoard?.model == model ? onBoard?.chatID ?? chatID : chatID
    }

    func page(of model: ChatDrawing) async -> ModelPage? {
        guard let file = await conversation.drawingFile(model.id, inChat: source(of: model), isModel: true),
              let text = String(data: file, encoding: .utf8) else { return nil }
        return ModelPage(text)
    }

    private static func normalized(_ title: String) -> String {
        title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }
}
