import Foundation

// A drawing or a 3D model an answer made, as the chat keeps it: its title and the id its file is named by (the SVG of
// a drawing, the HTML page of a model).
nonisolated struct ChatDrawing: Identifiable, Equatable, Sendable {
    let id: UUID
    let title: String
    var isModel = false
}
