import Foundation

// A job's conversation with Claude, kept in the job's own folder so it lives and dies with the job. Claude writes it
// under its own folder, where other processes on this Mac may clean it up, so Umi moves it out by its exact name.
nonisolated struct JobConversation: Sendable {
    // The name Claude knows the conversation by: the job's id as the job's launch gives it.
    static func sessionID(of jobID: UUID) -> String {
        jobID.uuidString.lowercased()
    }

    // How a missing conversation is told from one that could not be moved.
    enum Kept: Equatable, Sendable {
        case none
        case file(URL)
    }

    private let jobsFolder: URL
    private let claudeFolder: URL

    init(jobsFolder: URL, claudeFolder: URL) {
        self.jobsFolder = jobsFolder
        self.claudeFolder = claudeFolder
    }

    func keptFile(of jobID: UUID) -> URL {
        jobsFolder.appending(path: jobID.uuidString).appending(path: Self.fileName(of: jobID))
    }

    // The conversation in the job's folder, after moving in the one Claude left in its place; none when the job has
    // never written one.
    @concurrent
    func kept(of jobID: UUID) async throws -> Kept {
        let fileManager = FileManager.default
        let kept = keptFile(of: jobID)
        if let claudes = claudesFile(of: jobID, fileManager: fileManager), !fileManager.fileExists(atPath: kept.path) {
            try fileManager.moveItem(at: claudes, to: kept)
        }
        return fileManager.fileExists(atPath: kept.path) ? .file(kept) : .none
    }

    // The job's folder, its backups of the files it changed, and a conversation Claude left in its place; each by
    // its exact path, never anything else under Claude's folder.
    @concurrent
    func remove(_ jobID: UUID) async throws {
        let fileManager = FileManager.default
        var places = [jobsFolder.appending(path: jobID.uuidString), fileHistory(of: jobID)]
        if let claudes = claudesFile(of: jobID, fileManager: fileManager) {
            places.append(claudes)
        }
        for place in places where fileManager.fileExists(atPath: place.path) {
            try fileManager.removeItem(at: place)
        }
    }

    // Looked for by its exact name, one level under Claude's projects folder: the folder's own name is Claude's
    // to make, and is not rebuilt here.
    private func claudesFile(of jobID: UUID, fileManager: FileManager) -> URL? {
        let projects = claudeFolder.appending(path: "projects")
        let folders = (try? fileManager.contentsOfDirectory(atPath: projects.path)) ?? []
        for folder in folders {
            let file = projects.appending(path: folder).appending(path: Self.fileName(of: jobID))
            if fileManager.fileExists(atPath: file.path) {
                return file
            }
        }
        return nil
    }

    private func fileHistory(of jobID: UUID) -> URL {
        claudeFolder.appending(path: "file-history").appending(path: Self.sessionID(of: jobID))
    }

    private static func fileName(of jobID: UUID) -> String {
        sessionID(of: jobID) + ".jsonl"
    }
}
