import Foundation
import OSLog

// Jobs run on Claude whichever brain answers, so this checks and starts Claude itself, never the chosen brain.
struct ClaudeJobRunner {
    nonisolated static let workFolderName = "work"

    private let executable: ClaudeExecutable
    private let environment: [String: String]
    private let jobsFolder: URL
    private let conversations: JobConversation
    // Added to the environment of the job's process alone; empty except in a proof that cuts the job's internet.
    private let launchEnvironment: [String: String]
    private let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Umi", category: "Jobs")

    init(
        executable: ClaudeExecutable,
        environment: [String: String],
        jobsFolder: URL,
        claudeFolder: URL,
        launchEnvironment: [String: String] = [:]
    ) {
        self.executable = executable
        self.environment = environment
        self.launchEnvironment = launchEnvironment
        self.jobsFolder = jobsFolder
        conversations = JobConversation(jobsFolder: jobsFolder, claudeFolder: claudeFolder)
    }

    // The login is checked the way the job will run; a check that cannot answer starts no job.
    func refusal() async -> JobStart.Refusal? {
        guard let executableURL = executable.locate(environment: environment) else { return .claudeNotInstalled }
        do {
            let output = try await StatusCommand(
                executableURL: executableURL,
                arguments: ["auth", "status", "--json"],
                environment: JobLaunch.environment(from: environment)
            ).run()
            let isSubscription = JobLogin.isSubscription(statusOutput: output.standardOutput)
            logger.notice("The job's Claude login is a Claude subscription: \(isSubscription, privacy: .public)")
            return isSubscription ? nil : .claudeNotSignedIn
        } catch is CancellationError {
            return nil
        } catch {
            logger.error("The job's Claude login could not be checked, so no job starts")
            return .claudeNotSignedIn
        }
    }

    private func launch(jobID: UUID) async throws -> JobLaunch {
        guard let executableURL = executable.locate(environment: environment) else {
            throw BrainError.notInstalled(.claude)
        }
        let workFolder = workFolder(jobID: jobID)
        try await Self.makeFolder(workFolder)
        return JobLaunch(
            executableURL: executableURL,
            workFolder: workFolder,
            jobID: jobID,
            appEnvironment: environment,
            adding: launchEnvironment
        )
    }

    // The launch that carries a job on: it takes up the job's own kept conversation, moved in from Claude's place
    // first, or, when the job never wrote one, starts it over in its own folder under its own id.
    func wakeLaunch(jobID: UUID) async throws -> JobLaunch {
        guard let executableURL = executable.locate(environment: environment) else {
            throw BrainError.notInstalled(.claude)
        }
        let workFolder = workFolder(jobID: jobID)
        try await Self.makeFolder(workFolder)
        var conversation: URL?
        if case .file(let file) = try await conversations.kept(of: jobID) {
            conversation = file
        }
        return JobLaunch(
            executableURL: executableURL,
            workFolder: workFolder,
            jobID: jobID,
            resuming: conversation,
            appEnvironment: environment,
            adding: launchEnvironment
        )
    }

    // After every run of the job's Claude, so the conversation is in the job's folder whatever ended the run.
    func keepConversation(jobID: UUID) async {
        do {
            if case .file = try await conversations.kept(of: jobID) {
                logger.notice("The job's conversation is kept in Jobs/\(jobID.uuidString, privacy: .public)")
            }
        } catch {
            logger.error("The job's conversation could not be kept: \((error as NSError).code, privacy: .public)")
        }
    }

    // The job's folder with its conversation, its backups in Claude's folder, and a conversation left in Claude's
    // place: each by its exact path. False when any could not be removed, each said in the log by its error code.
    @discardableResult
    func deleteFiles(jobID: UUID) async -> Bool {
        let failures = await conversations.remove(jobID)
        for code in failures {
            logger.error("A job's files could not be removed (\(code, privacy: .public))")
        }
        if failures.isEmpty {
            logger.notice("The job's folder and its kept conversation were removed")
        }
        return failures.isEmpty
    }

    // The job's folder, with a copy of each of the user's files its request names, made before the job starts.
    // A name that is not one of the offered files makes no folder; a folder whose copies failed is removed again.
    func prepare(
        jobID: UUID,
        copying names: [String],
        from offered: [JobUserFile]
    ) async -> Result<(launch: JobLaunch, copies: [JobFileCopies.Copy]), JobStart.Refusal> {
        let files: [JobUserFile]
        switch JobFileCopies.chosen(names, from: offered) {
        case .success(let chosen): files = chosen
        case .failure(let refusal): return .failure(refusal)
        }
        let launch: JobLaunch
        do {
            launch = try await self.launch(jobID: jobID)
        } catch {
            logger.error("No job started: its folder could not be made (\((error as NSError).code, privacy: .public))")
            return .failure(.couldNotStart)
        }
        do {
            let copies = try await JobFileCopies.copy(files, into: launch.workFolder)
            logger.notice("The job's folder holds copies of \(copies.count, privacy: .public) of the user's files")
            return .success((launch, copies))
        } catch {
            logger.error("No job started: a file could not be copied (\((error as NSError).code, privacy: .public))")
            await removeUnusedFolder(jobID: jobID)
            return .failure(.fileNotCopied)
        }
    }

    func workFolder(jobID: UUID) -> URL {
        jobsFolder.appending(path: jobID.uuidString).appending(path: Self.workFolderName)
    }

    // A job stopped before its process ran leaves no empty folder behind.
    func removeUnusedFolder(jobID: UUID) async {
        do {
            try await Self.remove(jobsFolder.appending(path: jobID.uuidString))
        } catch {
            logger.error("The unused job folder could not be removed: \((error as NSError).code, privacy: .public)")
        }
    }

    // A folder that cannot be listed shows no files; the log says so with the error's code only.
    func listedFiles(jobID: UUID) async -> [JobFile] {
        do {
            let files = try await files(jobID: jobID)
            let documents = files.count { $0.kind == .document }
            let count = files.count
            logger.notice("The job's folder holds \(count, privacy: .public) files")
            logger.notice("The job's folder holds \(documents, privacy: .public) documents")
            return files
        } catch {
            logger.error("The job's folder could not be listed: \((error as NSError).code, privacy: .public)")
            return []
        }
    }

    func files(jobID: UUID) async throws -> [JobFile] {
        try await JobFile.list(in: workFolder(jobID: jobID))
    }

    // A link or an alias named report.md would show another file's text, so only a plain file is read.
    func readReport(jobID: UUID) async -> JobReport? {
        let place = workFolder(jobID: jobID).appending(path: JobInstructions.reportName)
        do {
            guard await JobFile.checkedKind(of: place) == .document else { throw CocoaError(.fileReadNoPermission) }
            let report = try await JobReport.read(from: place)
            logger.notice("The job's report was read: \(report.blocks.count, privacy: .public) blocks")
            return report
        } catch {
            logger.error("The job's report could not be read: \((error as NSError).code, privacy: .public)")
            return nil
        }
    }

    @concurrent
    private static func makeFolder(_ folder: URL) async throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    @concurrent
    private static func remove(_ folder: URL) async throws {
        try FileManager.default.removeItem(at: folder)
    }
}
