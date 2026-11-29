import Foundation

// A file sent with a question, as the chat shows and saves it: its name and place, never its content.
nonisolated struct SentFile: Identifiable, Equatable, Sendable {
    static let pastedPictureName = "Pasted picture"

    let id: UUID
    let name: String
    // A pasted picture has no file, so it has no place.
    let place: URL?
}
