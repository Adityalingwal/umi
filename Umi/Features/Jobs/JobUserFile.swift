import Foundation

// A file the user gave with the question, offered to a job: only its name and its place. A job never gets the place,
// only a copy in its own folder.
nonisolated struct JobUserFile: Equatable, Sendable {
    let name: String
    // A pasted picture has no file, so it has no place and cannot be copied.
    let place: URL?
}
