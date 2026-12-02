enum BoardBrief {
    static func text(unfinished: Drawing?, lastComplete: Drawing?, isShown: Bool) -> String? {
        if let unfinished {
            return stoppedText(unfinished, lastComplete: lastComplete, isShown: isShown)
        }
        return lastComplete.map { currentText($0, isShown: isShown) }
    }

    private static func currentText(_ drawing: Drawing, isShown: Bool) -> String {
        let place = isShown ? "The board shows it now." : "The user closed the board; the drawing is still kept."
        return [
            "The board: the current drawing is \"\(drawing.title)\". \(place) An edit changes this drawing. "
                + "Its SVG:",
            drawing.document
        ].joined(separator: "\n")
    }

    private static func stoppedText(_ drawing: Drawing, lastComplete: Drawing?, isShown: Bool) -> String {
        let place = isShown ? "The board shows what was drawn so far." : "The user closed the board."
        let complete = lastComplete.map { "The last complete drawing, \"\($0.title)\", is kept." }
            ?? "There is no complete drawing."
        return [
            "The board: the user stopped a drawing while it was being drawn, \"\(drawing.title)\". \(place) "
                + "An edit changes this drawing. Its SVG, with the step groups drawn so far:",
            drawing.document,
            complete
        ].joined(separator: "\n")
    }
}
