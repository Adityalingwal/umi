import Foundation

// The one line a 3D model answer is: {"model":"Title","brief":"Brief"}.
nonisolated struct ModelHeader: Sendable {
    private static let opening = #"{"model""#
    private static let longestTitle = 60
    private static let longestBrief = 4_000

    let title: String
    let brief: String

    // The text so far may still become the opening of a model line, once it grows.
    static func mayBecomeOpening(_ text: Substring) -> Bool {
        let compact = compacted(text)
        return compact.count < opening.count && opening.hasPrefix(compact)
    }

    static func isOpening(_ text: Substring) -> Bool {
        compacted(text).hasPrefix(opening)
    }

    static func decode(_ text: String) throws -> ModelHeader {
        let line = text.split(whereSeparator: \.isNewline)
            .first { $0.contains { !$0.isWhitespace } }
            .map(String.init)
        guard let line, let wire = try? JSONDecoder().decode(Wire.self, from: Data(line.utf8)) else {
            throw ModelError.unreadableRequest
        }
        let title = wire.model.trimmingCharacters(in: .whitespacesAndNewlines)
        let brief = wire.brief.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty, !brief.isEmpty, brief.count <= longestBrief else { throw ModelError.unreadableRequest }
        return ModelHeader(title: String(title.prefix(longestTitle)), brief: brief)
    }

    private static func compacted(_ text: Substring) -> String {
        String(text.filter { !$0.isWhitespace }.prefix(opening.count))
    }

    private struct Wire: Decodable {
        let model: String
        let brief: String
    }
}
