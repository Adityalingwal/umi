import Foundation

// The files a job made, under Umi's line about its end: the job and each file's name in its folder, never a path.
nonisolated struct MadeFiles: Equatable, Sendable {
    let jobID: UUID
    let names: [String]
}
