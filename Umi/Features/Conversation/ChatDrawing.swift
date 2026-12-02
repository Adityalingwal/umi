import Foundation

// A drawing an answer drew, as the chat keeps it: its title and the id its SVG file is named by.
nonisolated struct ChatDrawing: Identifiable, Equatable, Sendable {
    let id: UUID
    let title: String
}
