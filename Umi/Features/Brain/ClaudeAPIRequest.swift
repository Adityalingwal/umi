import Foundation

nonisolated struct ClaudeAPIRequest: Sendable {
    private static let address = "https://api.anthropic.com/v1/messages"
    private static let version = "2026-10-21"
    // Generous, so a long drawing is never cut; only the tokens written are billed.
    private static let mostTokens = 32_000
    // A 3D model's page is about three times the largest one seen; only the tokens written are billed.
    private static let mostModelTokens = 75_000
    // The model call may think for minutes before it writes; the API's pings keep the stream alive, but the request
    // does not give up before a build of ten minutes could have ended.
    private static let modelIdleLimit = TimeInterval(600)

    let urlRequest: URLRequest
    let pictureCount: Int
    let toolsText: String
    // Nil for a request that has no chat to judge a cache by.
    let cache: ClaudeCacheRequest?

    @concurrent
    static func make(for question: BrainQuestion, key: ClaudeAPIKey) async throws -> ClaudeAPIRequest {
        guard let url = URL(string: address) else {
            throw ClaudeAPIProblem.cannotConnect(urlErrorCode: URLError.badURL.rawValue)
        }
        let stable = ClaudeStablePart(for: question)
        let content = ClaudeContent.newTurn(for: question, startingWith: stable.newTurnFileBlocks)
        let body: [String: Any] = [
            "model": ClaudeSubscription.model,
            "max_tokens": mostTokens,
            "stream": true,
            "tools": stable.tools,
            "system": stable.system,
            "messages": stable.messages + [["role": "user", "content": content]],
            "output_config": ["effort": ClaudeSubscription.effort]
        ]
        let cache = ClaudeCacheRequest(
            chatID: question.chatID, blocks: try stable.cacheBlocks(), marks: stable.marks,
            fileTexts: question.givenFileTexts.count, filesAreInNewTurn: !stable.newTurnFiles.isEmpty
        )
        return try ClaudeAPIRequest(
            body: body, url: url, key: key, content: content,
            idleLimit: nil, toolsText: ClaudeAPIWebTools.described, cache: cache
        )
    }

    // No web tools and the 3D prompt as its instructions: the second call of a 3D model.
    @concurrent
    static func makeModel(for model: ModelRequest, key: ClaudeAPIKey) async throws -> ClaudeAPIRequest {
        guard let url = URL(string: address) else {
            throw ClaudeAPIProblem.cannotConnect(urlErrorCode: URLError.badURL.rawValue)
        }
        let content = ModelContent.claudeBlocks(for: model)
        let body: [String: Any] = [
            "model": ClaudeSubscription.model,
            "max_tokens": mostModelTokens,
            "stream": true,
            "system": [["type": "text", "text": ModelPrompt.page]],
            "messages": [["role": "user", "content": content]],
            "output_config": ["effort": ClaudeSubscription.effort]
        ]
        return try ClaudeAPIRequest(
            body: body, url: url, key: key, content: content, idleLimit: modelIdleLimit, toolsText: "none", cache: nil
        )
    }

    private init(
        body: [String: Any],
        url: URL,
        key: ClaudeAPIKey,
        content: [[String: Any]],
        idleLimit: TimeInterval?,
        toolsText: String,
        cache: ClaudeCacheRequest?
    ) throws {
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "content-type")
        request.setValue(key.value, forHTTPHeaderField: "x-api-key")
        request.setValue(Self.version, forHTTPHeaderField: "anthropic-version")
        if let idleLimit {
            request.timeoutInterval = idleLimit
        }
        // Sorted keys, so the same stable part is the same bytes in every request.
        request.httpBody = try JSONSerialization.data(withJSONObject: body, options: .sortedKeys)
        urlRequest = request
        pictureCount = content.count { $0["type"] as? String == "image" }
        self.toolsText = toolsText
        self.cache = cache
    }
}
