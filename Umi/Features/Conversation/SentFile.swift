import Foundation

// A file sent with a question, as the chat shows and saves it: its name and place, never its content.
nonisolated struct SentFile: Identifiable, Equatable, Sendable {
    // Where a later question in the chat reads the file again from.
    enum Source: Sendable {
        case file(URL)
        case keptPicture(URL)
    }

    static let pastedPictureName = "Pasted picture"

    let id: UUID
    let name: String
    // A pasted picture has no file, so it has no place.
    let place: URL?
    // A pasted picture sent with a question is kept in its chat's folder: its path inside the chats store's folder.
    // A picture pasted before pictures were kept has none.
    var keptPicture: String?
}
