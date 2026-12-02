import Foundation

// A drawing kept in its chat, read again from its file: the SVG goes through the same cleaning as a brain's drawing.
struct SavedDrawing: Identifiable {
    // Cleaning can write up to six characters for one it read (an escaped quote), so a kept file may be six times the
    // most a brain's drawing may hold; it is cleaned again on read, with the same other limits.
    private static let mostFileCharacters = 6 * SVGScanner.mostCharacters

    let id: UUID
    let drawing: Drawing

    init(id: UUID, drawing: Drawing) {
        self.id = id
        self.drawing = drawing
    }

    // Nil when the file is not a whole drawing with a step.
    init?(id: UUID, title: String, svg: Data) {
        guard let text = String(data: svg, encoding: .utf8) else { return nil }
        var scanner = SVGScanner(mostCharacters: Self.mostFileCharacters)
        var definitions: [String] = []
        var steps: [DrawingStep] = []
        do {
            _ = try scanner.add(text)
            try scanner.end()
        } catch {
            return nil
        }
        while let part = scanner.nextPart() {
            switch part {
            case .definitions(let markup): definitions.append(markup)
            case .step(let step): steps.append(step)
            }
        }
        guard scanner.isClosed, !steps.isEmpty else { return nil }
        self.init(id: id, drawing: Drawing(title: title, definitions: definitions, steps: steps))
    }

    func isNamed(_ title: String) -> Bool {
        Self.normalized(drawing.title) == Self.normalized(title)
    }

    static func normalized(_ title: String) -> String {
        title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }
}

// A kept drawing's file as the chat's folder holds it, before it is read.
struct KeptDrawingFile {
    let id: UUID
    let title: String
    let svg: Data
}
