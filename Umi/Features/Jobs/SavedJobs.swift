import Foundation
import OSLog

// The jobs kept on this Mac: read once when Umi starts, and every change to a job written, in order.
final class SavedJobs {
    private let records: JobRecords
    private let log = JobLog()
    private let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Umi", category: "Jobs")
    private var writing: Task<Void, Never>?
    private var isRead = false

    init(records: JobRecords) {
        self.records = records
    }

    // A job that keeps its conversation and was working when Umi quit waits to be carried on when Umi opens, with
    // nothing said; its record is written again as it now reads. An older job has no conversation to carry on: it did
    // not finish, with no banner and no spoken line.
    func read() async -> [Job] {
        guard !isRead else { return [] }
        isRead = true
        log.readingFrom(records.folderPath)
        let reading: JobRecords.Reading
        do {
            reading = try await records.read()
        } catch {
            logger.error("The saved jobs could not be read: \((error as NSError).code, privacy: .public)")
            return []
        }
        var jobs = reading.jobs
        let quit = jobs.indices.filter { jobs[$0].isWorking }
        for index in quit {
            jobs[index].state = jobs[index].keepsConversation ? .waitingForInternet : .failed(.umiQuit)
            save(jobs[index])
        }
        let carriedOn = quit.count { jobs[$0].state == .waitingForInternet }
        log.read(reading, carriedOnCount: carriedOn, quitCount: quit.count - carriedOn)
        return jobs
    }

    func save(_ job: Job) {
        let previous = writing
        writing = Task { [records, logger] in
            await previous?.value
            do {
                try await records.write(job)
            } catch {
                logger.error("A job's record could not be saved: \((error as NSError).code, privacy: .public)")
            }
        }
    }

    // Only waits for the writes asked for so far.
    func written() async {
        await writing?.value
    }
}
