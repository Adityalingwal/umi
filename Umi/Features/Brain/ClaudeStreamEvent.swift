import Foundation

nonisolated enum ClaudeStreamEvent {
    case started(apiKeySource: String, model: String, tools: [String])
    case text(String)
    case toolStarted(name: String)
    // A message that ends to call a tool is not the answer's end, so it is not this event.
    case messageEnded
    case apiError(BrainError)
    case connectionLost
    // The cached tokens the turn's result reports, when it does.
    case finished(cacheRead: Int?, cacheCreated: Int?)
    case failed
    case other

    init(line: String) {
        guard let object = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any],
              let type = object["type"] as? String else {
            self = .other
            return
        }
        switch type {
        case "system" where object["subtype"] as? String == "init":
            self = .started(
                apiKeySource: object["apiKeySource"] as? String ?? "unknown",
                model: object["model"] as? String ?? "unknown",
                tools: (object["tools"] as? [String] ?? []).sorted()
            )
        case "system" where object["subtype"] as? String == "api_retry" && object["error_status"] is NSNull:
            self = .connectionLost
        case "assistant" where object["error"] is String:
            self = .apiError(Self.failure(error: object["error"] as? String, apiError: object["api_error"] as? String))
        case "stream_event":
            self = Self.streamEvent(object["event"] as? [String: Any])
        case "result":
            let usage = object["usage"] as? [String: Any]
            self = object["is_error"] as? Bool == true
                ? .failed
                : .finished(
                    cacheRead: usage?["cache_read_input_tokens"] as? Int,
                    cacheCreated: usage?["cache_creation_input_tokens"] as? Int
                )
        default:
            self = .other
        }
    }

    private static func failure(error: String?, apiError: String?) -> BrainError {
        switch (error, apiError) {
        case ("authentication_failed", _): .notSignedIn(.claude)
        case ("rate_limit", _), ("billing_error", _): .limitReached(.claude)
        case (_, "connection_failed"): .noInternet
        default: .failed(.claude)
        }
    }

    private static func streamEvent(_ event: [String: Any]?) -> ClaudeStreamEvent {
        switch event?["type"] as? String {
        case "content_block_delta": text(in: event).map(Self.text) ?? .other
        case "content_block_start": toolName(in: event).map(Self.toolStarted) ?? .other
        case "message_delta": stopReason(in: event).map { $0 == "tool_use" ? .other : .messageEnded } ?? .other
        default: .other
        }
    }

    private static func toolName(in event: [String: Any]?) -> String? {
        guard let block = event?["content_block"] as? [String: Any], block["type"] as? String == "tool_use" else {
            return nil
        }
        return block["name"] as? String ?? "unknown"
    }

    private static func stopReason(in event: [String: Any]?) -> String? {
        (event?["delta"] as? [String: Any])?["stop_reason"] as? String
    }

    private static func text(in event: [String: Any]?) -> String? {
        guard let delta = event?["delta"] as? [String: Any],
              delta["type"] as? String == "text_delta" else {
            return nil
        }
        return delta["text"] as? String
    }
}
