import Foundation

nonisolated struct ClaudeMessage: Sendable {
    let line: Data
    let pictureCount: Int

    init(for question: BrainQuestion, later changes: KeptContext.Changes? = nil) throws {
        try self.init(content: ClaudeContent.blocks(for: question, later: changes))
    }

    init(for request: ModelRequest) throws {
        try self.init(content: ModelContent.claudeBlocks(for: request))
    }

    private init(content: [[String: Any]]) throws {
        pictureCount = content.count { $0["type"] as? String == "image" }
        let message: [String: Any] = ["type": "user", "message": ["role": "user", "content": content]]
        var line = try JSONSerialization.data(withJSONObject: message)
        line.append(UInt8(ascii: "\n"))
        self.line = line
    }
}
