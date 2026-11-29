import Foundation

nonisolated enum CodexTurnRequest {
    @concurrent
    static func line(id: Int, threadID: String, effort: String, question: BrainQuestion) async throws -> Data {
        let context: [[String: Any]] = ([question.earlierExchangesText, question.boardBrief, question.jobBrief]
            .compactMap(\.self) + question.givenDocumentTexts)
            .map { ["type": "text", "text": $0] }
        let pictures: [[String: Any]] = ([question.screenJPEG] + question.givenPictures).map { jpeg in
            ["type": "image", "url": "data:image/jpeg;base64,\(jpeg.base64EncodedString())"]
        }
        let lines = [question.screenSizeText, question.givenPicturesText, question.userMark?.text, question.text]
            .compactMap(\.self)
        let input = context + pictures + [["type": "text", "text": lines.joined(separator: "\n")]]
        let params: [String: Any] = ["threadId": threadID, "effort": effort, "input": input]
        return try CodexLine.request(id: id, method: "turn/start", params: params)
    }
}
