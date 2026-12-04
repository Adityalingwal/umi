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
    // never written one. A place that cannot be read throws, so it is never taken for a job with no conversation.
    @concurrent
    func kept(of jobID: UUID) async throws -> Kept {
        let fileManager = FileManager.default
        let kept = keptFile(of: jobID)
        if !fileManager.fileExists(atPath: kept.path),
           let claudes = try claudesFile(of: jobID, fileManager: fileManager) {
            try fileManager.moveItem(at: claudes, to: kept)
        }
        return fileManager.fileExists(atPath: kept.path) ? .file(kept) : .none
    }

    // The job's folder, its backups of the files it changed, and a conversation Claude left in its place; each by
    // its exact path, never anything else under Claude's folder, and each tried whatever the others did. What could
    // not be removed comes back as error codes, so nothing is taken for deleted that is not.
    @concurrent
    func remove(_ jobID: UUID) async -> [Int] {
        let fileManager = FileManager.default
        var places = [jobsFolder.appending(path: jobID.uuidString), fileHistory(of: jobID)]
        var failures: [Int] = []
        do {
            if let claudes = try claudesFile(of: jobID, fileManager: fileManager) {
                places.append(claudes)
            }
        } catch {
            failures.append((error as NSError).code)
        }
        for place in places {
            do {
                try fileManager.removeItem(at: place)
            } catch let error as NSError where error.domain == NSCocoaErrorDomain
                && (error.code == NSFileNoSuchFileError || error.code == NSFileReadNoSuchFileError) {
                continue
            } catch {
                failures.append((error as NSError).code)
            }
        }
        return failures
    }

    // Looked for by its exact name, one level under Claude's projects folder: the folder's own name is Claude's
    // to make, and is not rebuilt here. No projects folder means no file; a folder that cannot be listed throws.
    private func claudesFile(of jobID: UUID, fileManager: FileManager) throws -> URL? {
        let projects = claudeFolder.appending(path: "projects")
        let folders: [String]
        do {
            folders = try fileManager.contentsOfDirectory(atPath: projects.path)
        } catch let error as NSError where error.domain == NSCocoaErrorDomain
            && (error.code == NSFileNoSuchFileError || error.code == NSFileReadNoSuchFileError) {
            return nil
        }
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
