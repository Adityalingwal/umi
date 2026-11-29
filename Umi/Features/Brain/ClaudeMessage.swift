import Foundation

nonisolated struct ClaudeMessage: Sendable {
    let line: Data
    let pictureCount: Int

    init(for question: BrainQuestion) throws {
        let context = ([question.earlierExchangesText, question.boardBrief, question.jobBrief].compactMap(\.self)
            + question.givenDocumentTexts).map(Self.text)
        let pictures = ([question.screenJPEG] + question.givenPictures).map(Self.image)
        let lines = [question.screenSizeText, question.givenPicturesText, question.userMark?.text, question.text]
            .compactMap(\.self)
            .map(Self.text)
        let content = context + pictures + lines
        pictureCount = content.count { $0["type"] as? String == "image" }
        let message: [String: Any] = ["type": "user", "message": ["role": "user", "content": content]]
        var line = try JSONSerialization.data(withJSONObject: message)
        line.append(UInt8(ascii: "\n"))
        self.line = line
    }

    private static func text(_ text: String) -> [String: Any] {
        ["type": "text", "text": text]
    }

    private static func image(_ jpeg: Data) -> [String: Any] {
        ["type": "image", "source": ["type": "base64", "media_type": "image/jpeg", "data": jpeg.base64EncodedString()]]
    }
}
