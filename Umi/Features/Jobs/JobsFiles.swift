import Foundation

// A job's files: read again when asked, opened from the folder of the job that shows them.
extension Jobs {
    // The folder is read again each time, so a file added or removed since the job ended is shown as it is now.
    func refreshFiles(of jobID: UUID) async {
        guard let job = job(jobID), !job.isWorking else { return }
        setFiles(await runner.listedFiles(jobID: jobID), jobID: jobID)
    }

    // The file is looked for in the folder of the job whose card, page or chat line shows it, never another job's.
    // False when it is no longer there, so nothing is opened or shown in its place.
    @discardableResult
    func open(fileNamed name: String, of jobID: UUID) async -> Bool {
        guard job(jobID) != nil else { return false }
        return await opener.open(fileNamed: name, in: runner.workFolder(jobID: jobID))
    }

    func kind(ofFileNamed name: String, of jobID: UUID) async -> JobFile.Kind? {
        guard job(jobID) != nil else { return nil }
        return await opener.kind(ofFileNamed: name, in: runner.workFolder(jobID: jobID))
    }

    func report(of jobID: UUID) async -> JobReport? {
        guard let job = job(jobID), case .done = job.state else { return nil }
        return await runner.readReport(jobID: jobID)
    }
}
