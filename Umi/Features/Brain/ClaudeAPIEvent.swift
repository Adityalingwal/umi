import Foundation

nonisolated enum ClaudeAPIEvent {
    enum StopReason: String {
        case endTurn = "end_turn"
        case maxTokens = "max_tokens"
        case stopSequence = "stop_sequence"
        case toolUse = "tool_use"
        case pauseTurn = "pause_turn"
        case refusal
        case contextWindowExceeded = "model_context_window_exceeded"
        case unknown
    }

    case started(ClaudeAPIUsage)
    case text(String)
    case toolStarted(name: String)
    case stopped(reason: StopReason, usage: ClaudeAPIUsage)
    case finished
    case failed(ClaudeAPIProblem.Kind)
    case other

    init(line: String) {
        guard line.hasPrefix("data:"),
              let object = try? JSONSerialization.jsonObject(with: Data(line.dropFirst(5).utf8)) as? [String: Any],
              let type = object["type"] as? String else {
            self = .other
            return
        }
        switch type {
        case "message_start":
            let message = object["message"] as? [String: Any]
            self = .started(ClaudeAPIUsage(message?["usage"] as? [String: Any]))
        case "content_block_start":
            self = Self.toolName(in: object["content_block"] as? [String: Any]).map(Self.toolStarted) ?? .other
        case "content_block_delta":
            self = Self.text(in: object["delta"] as? [String: Any]).map(Self.text) ?? .other
        case "message_delta":
            let delta = object["delta"] as? [String: Any]
            self = .stopped(
                reason: (delta?["stop_reason"] as? String).flatMap(StopReason.init(rawValue:)) ?? .unknown,
                usage: ClaudeAPIUsage(object["usage"] as? [String: Any])
            )
        case "message_stop":
            self = .finished
        case "error":
            self = .failed(ClaudeAPIProblem.Kind(object["error"] as? [String: Any]))
        default:
            self = .other
        }
    }

    private static func toolName(in block: [String: Any]?) -> String? {
        guard block?["type"] as? String == "server_tool_use" else { return nil }
        return block?["name"] as? String ?? "unknown"
    }

    private static func text(in delta: [String: Any]?) -> String? {
        guard delta?["type"] as? String == "text_delta" else { return nil }
        return delta?["text"] as? String
    }
}
