import Foundation

nonisolated enum CodexTurnRequest {
    // Codex's fast mode, on every turn.
    static let serviceTier = "priority"

    // `later` is nil for the first question of a thread, which gets the chat's earlier exchanges as text; a later one
    // gets only what changed.
    @concurrent
    static func line(
        id: Int,
        threadID: String,
        effort: String,
        question: BrainQuestion,
        later changes: KeptContext.Changes?
    ) async throws -> Data {
        let texts = changes.map(question.laterContextTexts(sending:)) ?? question.contextTexts
        let context: [[String: Any]] = texts.map { ["type": "text", "text": $0] }
        let pictures: [[String: Any]] = ([question.screenJPEG] + question.givenPictures).map { jpeg in
            ["type": "image", "url": "data:image/jpeg;base64,\(jpeg.base64EncodedString())"]
        }
        let input = context + pictures + [["type": "text", "text": question.closingLines.joined(separator: "\n")]]
        return try CodexLine.request(id: id, method: "turn/start", params: params(threadID, effort, input))
    }

    static func line(id: Int, threadID: String, effort: String, model request: ModelRequest) throws -> Data {
        let input = ModelContent.codexInput(for: request)
        return try CodexLine.request(id: id, method: "turn/start", params: params(threadID, effort, input))
    }

    private static func params(_ threadID: String, _ effort: String, _ input: [[String: Any]]) -> [String: Any] {
        ["threadId": threadID, "effort": effort, "serviceTier": serviceTier, "input": input]
    }
}
