import Foundation

// The question's content blocks, the same over the CLI and the API.
nonisolated enum ClaudeContent {
    static func blocks(for question: BrainQuestion) -> [[String: Any]] {
        let context = ([question.earlierExchangesText, question.boardBrief, question.jobBrief].compactMap(\.self)
            + question.givenDocumentTexts).map(text)
        let pictures = ([question.screenJPEG] + question.givenPictures).map(image)
        return context + pictures + question.closingLines.map(text)
    }

    private static func text(_ text: String) -> [String: Any] {
        ["type": "text", "text": text]
    }

    private static func image(_ jpeg: Data) -> [String: Any] {
        ["type": "image", "source": ["type": "base64", "media_type": "image/jpeg", "data": jpeg.base64EncodedString()]]
    }
}
