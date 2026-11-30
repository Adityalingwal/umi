nonisolated enum ClaudeAPIWebTools {
    private struct Tool {
        let type: String
        let name: String
        var mostPageTokens: Int?
    }

    private static let mostUses = 5
    // Web search and page reading only, run by the API itself: no tool that runs a command or reads or writes a file.
    // A fetched page is cut at about 40 kB of text, so one long page keeps a lookup near the spec's price.
    private static let tools = [
        Tool(type: "web_search_20250305", name: "web_search"),
        Tool(type: "web_fetch_20250910", name: "web_fetch", mostPageTokens: 10_000)
    ]

    static var definitions: [[String: Any]] {
        tools.map { tool in
            var definition: [String: Any] = ["type": tool.type, "name": tool.name, "max_uses": mostUses]
            if let mostPageTokens = tool.mostPageTokens {
                definition["max_content_tokens"] = mostPageTokens
            }
            return definition
        }
    }

    static var described: String {
        tools.map { tool in
            let pageLimit = tool.mostPageTokens.map { ", at most \($0) tokens of a page" } ?? ""
            return "\(tool.name) (\(tool.type), at most \(mostUses) uses\(pageLimit))"
        }.joined(separator: ", ")
    }

    // A tool name comes from the API's stream, so only the names Umi gave it are written as they are.
    static func loggedName(_ name: String) -> String {
        tools.contains { $0.name == name } ? name : "other"
    }
}
