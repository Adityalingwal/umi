import Foundation

// A file the user gave with the question, offered to a job: its name and what its copy is made from. A job never gets
// the place, only a copy in its own folder.
nonisolated struct JobUserFile: Hashable, Sendable {
    enum Source: Hashable, Sendable {
        // A kind the job's Read tool takes: the file itself is copied.
        case file(URL)
        // A kind the job's Read tool refuses: Umi's own reading of it is written instead, its text or its picture.
        case text(String)
        case pictureJPEG(Data)
        // A pasted picture has no file, and #109 never writes it anywhere.
        case pastedPicture
        case unusableKind
    }

    let name: String
    let source: Source

    var isOwnFile: Bool {
        if case .file = source { true } else { false }
    }
}
