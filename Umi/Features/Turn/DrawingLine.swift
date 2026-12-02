import Foundation

nonisolated enum DrawingLine {
    case newDrawing(String)
    case edit(String)
    case reopen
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
        if wire.reopen != nil {
            return .reopen
        }
        let shortTitle = String(title.prefix(longestTitle))
        return wire.edit == nil ? .newDrawing(shortTitle) : .edit(shortTitle)
    }
}

private nonisolated struct Wire: Decodable {
    let drawing: String?
    let edit: String?
    let reopen: String?
    let say: String?
}
