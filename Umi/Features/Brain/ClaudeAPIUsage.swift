// The token counts the API reports for one answer. Only numbers, so they may be logged.
nonisolated struct ClaudeAPIUsage: Sendable {
    var input = 0
    var cacheWrite = 0
    var cacheWriteForAnHour = 0
    var cacheRead = 0
    var output = 0

    init(_ usage: [String: Any]?) {
        input = usage?["input_tokens"] as? Int ?? 0
        cacheWrite = usage?["cache_creation_input_tokens"] as? Int ?? 0
        cacheWriteForAnHour = (usage?["cache_creation"] as? [String: Any])?["ephemeral_1h_input_tokens"] as? Int ?? 0
        cacheRead = usage?["cache_read_input_tokens"] as? Int ?? 0
        output = usage?["output_tokens"] as? Int ?? 0
    }

    // A message_delta repeats some counts as totals so far; a count it leaves out stays as it was.
    mutating func update(with later: ClaudeAPIUsage) {
        input = max(input, later.input)
        cacheWrite = max(cacheWrite, later.cacheWrite)
        cacheWriteForAnHour = max(cacheWriteForAnHour, later.cacheWriteForAnHour)
        cacheRead = max(cacheRead, later.cacheRead)
        output = max(output, later.output)
    }
}
