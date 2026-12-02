enum BoardBrief {
    // The SVG of the chat's other kept drawings goes along newest first, up to this many characters in all.
    private static let mostCharacters = 40_000

    static func text(held: ChatDrawings.Held?, saved: [SavedDrawing], isShown: Bool) -> String? {
        guard held != nil || !saved.isEmpty else { return nil }
        let others = saved.filter { $0.id != held?.id }
        var parts: [String] = []
        if !saved.isEmpty {
            let titles = saved.map { "\"\($0.drawing.title)\"" }.joined(separator: ", ")
            parts.append("The chat's kept drawings, oldest first: \(titles).")
        }
        if let held {
            parts.append(heldText(held, isShown: isShown))
        } else {
            parts.append("The board shows no drawing now.")
        }
        parts += othersText(others)
        return parts.joined(separator: "\n")
    }

    private static func heldText(_ held: ChatDrawings.Held, isShown: Bool) -> String {
        let drawing = held.drawing
        if held.isStopped {
            let place = isShown ? "The board shows what was drawn so far." : "The user closed the board."
            return [
                "The board: the user stopped a drawing while it was being drawn, \"\(drawing.title)\". \(place) "
                    + "An edit changes this drawing. Its SVG, with the step groups drawn so far:",
                drawing.document
            ].joined(separator: "\n")
        }
        let place = isShown ? "The board shows it now." : "The user closed the board; the drawing is still kept."
        return [
            "The board: the current drawing is \"\(drawing.title)\". \(place) An edit changes this drawing. Its SVG:",
            drawing.document
        ].joined(separator: "\n")
    }

    private static func othersText(_ others: [SavedDrawing]) -> [String] {
        var parts: [String] = []
        var characters = 0
        for other in others.reversed() {
            let document = other.drawing.document
            guard characters + document.count <= mostCharacters else { continue }
            characters += document.count
            parts.append("The kept drawing \"\(other.drawing.title)\", not on the board. Its SVG:\n\(document)")
        }
        return parts
    }
}
