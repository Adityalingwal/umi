nonisolated enum ClaudeAPIWebTools {
    private static let mostUses = 5
    // Web search and page reading only, run by the API itself: no tool that runs a command or reads or writes a file.
    private static let tools = [
        (type: "web_search_20250305", name: "web_search"),
        (type: "web_fetch_20250910", name: "web_fetch")
    ]

    static var definitions: [[String: Any]] {
        tools.map { ["type": $0.type, "name": $0.name, "max_uses": mostUses] }
    }

    static var described: String {
        tools.map { "\($0.name) (\($0.type), at most \(mostUses) uses)" }.joined(separator: ", ")
    }

    // A tool name comes from the API's stream, so only the names Umi gave it are written as they are.
    static func loggedName(_ name: String) -> String {
        tools.contains { $0.name == name } ? name : "other"
    }
}
