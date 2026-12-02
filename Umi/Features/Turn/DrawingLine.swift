import Foundation

nonisolated enum DrawingLine {
    case newDrawing(String)
    // An edit may name the kept drawing it changes, when it is not the one on the board.
    case edit(String, base: String?)
    case reopen(String)
    case say(String)
    case definitions(String)
    case step(DrawingStep)

    private static let longestTitle = 60
    private static let longestSay = 300

    // A JSON line: the first line of a drawing answer, or the one sentence that comes with a show-again.
    static func decode(_ text: String) throws -> DrawingLine {
        let wire: Wire
        do {
            wire = try JSONDecoder().decode(Wire.self, from: Data(text.utf8))
        } catch {
            throw DrawingError.unreadableLine
        }
        let headers = [wire.drawing, wire.edit, wire.reopen].compactMap(\.self)
        if let say = wire.say?.trimmingCharacters(in: .whitespacesAndNewlines), headers.isEmpty {
            guard !say.isEmpty, say.count <= longestSay else { throw DrawingError.unreadableLine }
            return .say(say)
        }
        guard wire.say == nil, headers.count == 1,
              let title = headers.first?.trimmingCharacters(in: .whitespacesAndNewlines), !title.isEmpty
        else { throw DrawingError.unreadableLine }
        let shortTitle = String(title.prefix(longestTitle))
        if wire.reopen != nil {
            return .reopen(shortTitle)
        }
        guard wire.edit != nil else { return .newDrawing(shortTitle) }
        let base = wire.base?.trimmingCharacters(in: .whitespacesAndNewlines).prefix(longestTitle)
        return .edit(shortTitle, base: base.flatMap { $0.isEmpty ? nil : String($0) })
    }
}

private nonisolated struct Wire: Decodable {
    let drawing: String?
    let edit: String?
    let reopen: String?
    let base: String?
    let say: String?

    enum CodingKeys: String, CodingKey {
        case drawing, edit, reopen, say
        case base = "of"
    }
}
