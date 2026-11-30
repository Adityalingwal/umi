nonisolated struct ClaudeAPIUsage: Sendable {
    var input = 0
    var cacheWrite = 0
    var cacheWriteForAnHour = 0
    var cacheRead = 0
    var output = 0
    var webSearches = 0
    var webFetches = 0
    // Only the message_delta at the answer's end carries the final counts; a stream cut before it leaves them unknown.
    private(set) var hasFinalCounts = false

    init(_ usage: [String: Any]?) {
        input = usage?["input_tokens"] as? Int ?? 0
        cacheWrite = usage?["cache_creation_input_tokens"] as? Int ?? 0
        cacheWriteForAnHour = (usage?["cache_creation"] as? [String: Any])?["ephemeral_1h_input_tokens"] as? Int ?? 0
        cacheRead = usage?["cache_read_input_tokens"] as? Int ?? 0
        output = usage?["output_tokens"] as? Int ?? 0
        let serverTools = usage?["server_tool_use"] as? [String: Any]
        webSearches = serverTools?["web_search_requests"] as? Int ?? 0
        webFetches = serverTools?["web_fetch_requests"] as? Int ?? 0
    }

    // A message_delta repeats some counts as totals so far; a count it leaves out stays as it was.
    mutating func update(with later: ClaudeAPIUsage) {
        input = max(input, later.input)
        cacheWrite = max(cacheWrite, later.cacheWrite)
        cacheWriteForAnHour = max(cacheWriteForAnHour, later.cacheWriteForAnHour)
        cacheRead = max(cacheRead, later.cacheRead)
        output = max(output, later.output)
        webSearches = max(webSearches, later.webSearches)
        webFetches = max(webFetches, later.webFetches)
        hasFinalCounts = true
    }
}
