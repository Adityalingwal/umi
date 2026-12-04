import Foundation
import OSLog

// What the log says about a job's process: its ID, the switches with placeholders and only the tool names Umi gave it.
struct JobLog {
    private let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Umi", category: "Jobs")

    // Only lengths and counts: the name, the task and the file names are the user's words.
    func asked(_ request: JobRequest, offeredCount: Int) {
        let name = request.name.count
        let task = request.task.count
        let named = request.fileNames.count
        logger.notice("A job was asked for: a name of \(name, privacy: .public) characters")
        logger.notice("The job's task has \(task, privacy: .public) characters")
        logger.notice("The job's request names \(named, privacy: .public) files")
        logger.notice("The question that asked for the job came with \(offeredCount, privacy: .public) files")
    }

    func started(_ launch: JobLaunch, process: JobProcess, jobID: UUID, chatID: UUID?) {
        logger.notice("Started a job on Claude, process \(process.processID, privacy: .public)")
        #if DEBUG
        if let chatID {
            logger.notice("The job was started from chat \(chatID, privacy: .public)")
        }
        #endif
        logger.notice("The job runs in its own process group: \(process.hasOwnProcessGroup, privacy: .public)")
        logger.notice("The job works in Umi's folder: Jobs/\(jobID.uuidString, privacy: .public)/work")
        logger.notice("The job's session id: \(JobConversation.sessionID(of: jobID), privacy: .public)")
        logger.notice("The job's switches: <claude> \(launch.loggedArguments, privacy: .public)")
        let added = JobLaunch.addedVariables.keys.filter { launch.environment[$0] != nil }.sorted()
        let hasOverride = launch.environment.keys.contains(where: JobLaunch.isProviderOverride)
        logger.notice("The job's environment adds \(added.joined(separator: ", "), privacy: .public)")
        logger.notice("The job's environment holds a key, server or provider: \(hasOverride, privacy: .public)")
    }

    // The refusal is a fixed reason, never the user's words; it is given back as the start's outcome.
    func notStarted(_ refusal: JobStart.Refusal) -> JobStart {
        logger.notice("No job started: \(String(describing: refusal), privacy: .public)")
        return .refused(refusal)
    }

    // The refusal is a fixed reason, never the user's words.
    func notWoken(_ refusal: JobStart.Refusal) -> JobStart.Refusal {
        logger.notice("No job woken: \(String(describing: refusal), privacy: .public)")
        return refusal
    }

    func woke(_ jobID: UUID, resuming: Bool, because reason: JobCarryOn) {
        let id = jobID.uuidString
        logger.notice("The job is carried on because of \(reason.logName, privacy: .public)")
        if resuming {
            let session = JobConversation.sessionID(of: jobID)
            let file = "Jobs/\(id)/\(session).jsonl"
            logger.notice("The job was woken: it resumes its kept conversation \(file, privacy: .public)")
        } else {
            logger.notice("The job was woken with no kept conversation: it starts over under its own id")
        }
    }

    func stopped(_ process: JobProcess) {
        logger.notice("The job was stopped: its process \(process.processID, privacy: .public) was ended")
        logger.notice("The job's process group was signalled: \(process.hasOwnProcessGroup, privacy: .public)")
    }

    func stoppedAtQuit(_ process: JobProcess) {
        logger.notice("Umi quits: the job's process \(process.processID, privacy: .public) was ended")
    }

    // Which folder the jobs are read from, so a proof run shows it never reads the real one. Only in the Debug build,
    // which is the one that takes a folder at launch: its last name is public there, as the chat id is.
    func readingFrom(_ folder: URL) {
        #if DEBUG
        let bundleID = Bundle.main.bundleIdentifier ?? "Umi"
        let parent = folder.deletingLastPathComponent().lastPathComponent
        if folder.lastPathComponent == "Jobs", parent == bundleID {
            logger.notice("The saved jobs are read from Umi's own Jobs folder")
        } else {
            let name = folder.lastPathComponent
            logger.notice("The saved jobs are read from a folder given at launch, named \(name, privacy: .public)")
        }
        #endif
    }

    // Only counts and record file names: a record's text is the user's task and the job's result.
    func read(_ reading: JobRecords.Reading, carriedOnCount: Int, quitCount: Int) {
        let count = reading.jobs.count
        let setAside = JobRecords.setAsideName
        logger.notice("The saved jobs were read: \(count, privacy: .public) jobs")
        if carriedOnCount > 0 {
            logger.notice("\(carriedOnCount, privacy: .public) saved jobs were working when Umi quit: they carry on")
        }
        if quitCount > 0 {
            logger.notice("Older saved jobs working when Umi quit: \(quitCount, privacy: .public), did not finish")
        }
        for id in reading.setAside {
            let file = Self.recordFile(of: id)
            logger.error("A saved job could not be read: \(file, privacy: .public) was set aside")
            logger.notice("The set-aside record is named \(setAside, privacy: .public) and left out")
        }
        for id in reading.unreadable {
            let file = Self.recordFile(of: id)
            logger.error("A saved job could not be read nor set aside: \(file, privacy: .public) was left out")
        }
    }

    func claudeStarted(model: String, apiKeySource: String, tools: [String]) {
        logger.notice("The job's Claude started: model \(model, privacy: .public)")
        logger.notice("The job's Claude key source: \(apiKeySource, privacy: .public)")
        logger.notice("The job's tools: \(Self.loggedNames(tools), privacy: .public)")
    }

    func called(_ names: [String]) {
        logger.notice("The job called \(Self.loggedNames(names), privacy: .public)")
    }

    func refused(_ tools: [String]) {
        let count = tools.count
        let names = Self.loggedNames(tools)
        logger.notice("The job's Claude refused \(count, privacy: .public) tool calls: \(names, privacy: .public)")
    }

    private static func recordFile(of jobID: UUID) -> String {
        "Jobs/\(jobID.uuidString)/\(JobRecords.recordName)"
    }

    // A tool name comes from the job's process, so only the names Umi gave the job are written as they are.
    private static func loggedNames(_ names: [String]) -> String {
        names.map { JobLaunch.tools.contains($0) ? $0 : "other" }.joined(separator: ", ")
    }
}
