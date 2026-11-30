import Foundation

nonisolated struct ClaudeAPIRequest: Sendable {
    private static let address = "https://api.anthropic.com/v1/messages"
    private static let version = "2026-10-21"
    // Generous, so a long drawing is never cut; only the tokens written are billed.
    private static let mostTokens = 32_000

    let urlRequest: URLRequest
    let pictureCount: Int

    @concurrent
    static func make(for question: BrainQuestion, key: ClaudeAPIKey) async throws -> ClaudeAPIRequest {
        guard let url = URL(string: address) else {
            throw ClaudeAPIProblem.cannotConnect(urlErrorCode: URLError.badURL.rawValue)
        }
        let content = ClaudeContent.blocks(for: question)
        let body: [String: Any] = [
            "model": ClaudeSubscription.model,
            "max_tokens": mostTokens,
            "stream": true,
            "tools": ClaudeAPIWebTools.definitions,
            "system": [[
                "type": "text",
                "text": UmiPrompt.withWebLookups,
                "cache_control": ["type": "ephemeral", "ttl": "1h"]
            ]],
            "messages": [["role": "user", "content": content]],
            "output_config": ["effort": ClaudeSubscription.effort]
        ]
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "content-type")
        request.setValue(key.value, forHTTPHeaderField: "x-api-key")
        request.setValue(version, forHTTPHeaderField: "anthropic-version")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        return ClaudeAPIRequest(
            urlRequest: request,
            pictureCount: content.count { $0["type"] as? String == "image" }
        )
    }
}
