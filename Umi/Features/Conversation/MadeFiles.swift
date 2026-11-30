import Foundation

// The files a job made, under Umi's line about its end: the job and each file's name in its folder, never a path.
nonisolated struct MadeFiles: Equatable, Sendable {
    // One chip: a file's name, with an id of its own that is kept across quits.
    struct File: Identifiable, Equatable, Sendable {
        let id: UUID
        let name: String
    }

    let jobID: UUID
    let files: [File]

    init(jobID: UUID, files: [File]) {
        self.jobID = jobID
        self.files = files
    }

    init(jobID: UUID, names: [String]) {
        self.init(jobID: jobID, files: names.map { File(id: UUID(), name: $0) })
    }
}
