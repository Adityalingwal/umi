import Foundation

// Read from the built app's Keys.plist, which the build's "Write Keys" step fills from .env. Never logged.
nonisolated struct ClaudeAPIKey: Sendable {
    let value: String

    @concurrent
    static func fromBundle(_ bundleURL: URL) async -> ClaudeAPIKey? {
        let fileURL = bundleURL.appending(path: "Contents/Resources/Keys.plist")
        guard let keys = NSDictionary(contentsOf: fileURL),
              let value = keys["AnthropicAPIKey"] as? String,
              !value.isEmpty else {
            return nil
        }
        return ClaudeAPIKey(value: value)
    }
}
