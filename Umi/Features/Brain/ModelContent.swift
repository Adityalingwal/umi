import Foundation

nonisolated enum ModelContent {
    static func claudeBlocks(for request: ModelRequest) -> [[String: Any]] {
        let picture: [String: Any] = [
            "type": "image",
            "source": ["type": "base64", "media_type": "image/jpeg", "data": request.screenJPEG.base64EncodedString()]
        ]
        return [picture] + request.lines.map { ["type": "text", "text": $0] }
    }

    static func codexInput(for request: ModelRequest) -> [[String: Any]] {
        let picture: [String: Any] = [
            "type": "image", "url": "data:image/jpeg;base64,\(request.screenJPEG.base64EncodedString())"
        ]
        return [picture, ["type": "text", "text": request.lines.joined(separator: "\n")]]
    }
}
