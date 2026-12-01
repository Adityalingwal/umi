import Foundation

// A file or a pasted picture waiting above the text field for the next question.
nonisolated struct WaitingFile: Identifiable, Sendable {
    enum Source: Sendable {
        case file(URL)
        // Kept only in memory while it waits; it is written to its chat's folder only once a question is sent with it.
        case pastedPicture(Data)
    }

    let id: UUID
    let source: Source

    var name: String {
        switch source {
        case .file(let place): place.lastPathComponent
        case .pastedPicture: SentFile.pastedPictureName
        }
    }

    var sent: SentFile {
        switch source {
        case .file(let place): SentFile(id: id, name: name, place: place)
        case .pastedPicture: SentFile(id: id, name: name, place: nil)
        }
    }
}
