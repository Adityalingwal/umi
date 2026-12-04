import Foundation

nonisolated enum ClaudeContent {
    static func blocks(for question: BrainQuestion) -> [[String: Any]] {
        let context = question.contextTexts.map(text)
        let pictures = ([question.screenJPEG] + question.givenPictures).map(image)
        return context + pictures + question.closingLines.map(text)
    }

    // The new user turn of an API request: what the earlier turns and the system blocks do not hold.
    static func newTurn(for question: BrainQuestion) -> [[String: Any]] {
        let pictures = ([question.screenJPEG] + question.givenPictures).map(image)
        return question.currentTurnTexts.map(text) + pictures + question.closingLines.map(text)
    }

    private static func text(_ text: String) -> [String: Any] {
        ["type": "text", "text": text]
    }

    private static func image(_ jpeg: Data) -> [String: Any] {
        ["type": "image", "source": ["type": "base64", "media_type": "image/jpeg", "data": jpeg.base64EncodedString()]]
    }
}
