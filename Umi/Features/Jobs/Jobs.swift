import Foundation
import Observation
import OSLog

// Owns the jobs, saved ones included: the answer that asked for one may end or be stopped while the job goes on.
@Observable
final class Jobs {
    // Newest first; only the newest can be working.
    private(set) var all: [Job] = []
    @ObservationIgnored let endings: AsyncStream<Job>
    // Every job once its output is over, stopped ones too, with the files it left.
    @ObservationIgnored let settled: AsyncStream<Job>
    @ObservationIgnored private let endingContinuation: AsyncStream<Job>.Continuation
    @ObservationIgnored private let settledContinuation: AsyncStream<Job>.Continuation
    @ObservationIgnored private let runner: ClaudeJobRunner
    @ObservationIgnored private let opener: JobFileOpener
    @ObservationIgnored private let memory: MemoryStore
    @ObservationIgnored private let savedJobs: SavedJobs
    @ObservationIgnored private let folderWatch: JobFolderWatch
    @ObservationIgnored private let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Umi", category: "Jobs")
    @ObservationIgnored private let log = JobLog()
    @ObservationIgnored private var isStarting = false
    @ObservationIgnored private var startedSinceLaunch: Set<UUID> = []
    @ObservationIgnored private var process: JobProcess?
    @ObservationIgnored private var following: Task<Void, Never>?

    init(runner: ClaudeJobRunner, opener: JobFileOpener, records: JobRecords, memory: MemoryStore) {
        self.runner = runner
        self.opener = opener
        self.memory = memory
        savedJobs = SavedJobs(records: records)
        folderWatch = JobFolderWatch(runner: runner)
        (endings, endingContinuation) = AsyncStream.makeStream(of: Job.self)
        (settled, settledContinuation) = AsyncStream.makeStream(of: Job.self)
    }

    // The running job, or the last one until a new one starts.
    var shown: Job? {
        all.first
    }

    var isWorking: Bool {
        shown?.isWorking == true
    }

    func job(_ jobID: UUID) -> Job? {
        all.first { $0.id == jobID }
    }

    // Saved jobs are never sent anywhere, so only a job started since Umi opened may go to the brain. Newest first.
    var toldToQuestions: [Job] {
        all.filter { startedSinceLaunch.contains($0.id) }
    }

    // Runs once, before any question is taken, so the saved jobs are older than any job started after it.
    func load() async {
        all.append(contentsOf: await savedJobs.read())
    }

    func saved() async {
        await savedJobs.written()
    }

    // The job gets a copy of only the files its request names, out of the files the question was asked with.
    func start(_ request: JobRequest, offering offered: [JobUserFile], fromChat chatID: UUID) async -> JobStart {
        log.asked(request, offeredCount: offered.count)
        guard !isWorking, !isStarting else {
            logger.notice("No job started: a job is running")
            return .refused(.jobRunning)
        }
        isStarting = true
        defer { isStarting = false }
        if let refusal = await runner.refusal() {
            return log.notStarted(refusal)
        }
        guard !Task.isCancelled else {
            logger.notice("No job started: the question was stopped")
            return .cancelled
        }
        return await launch(request, offering: offered, fromChat: chatID)
    }

    // The job ends at once: its card says it was stopped and the notch is plain, with no banner and no spoken line.
    // Its process ends after it, and what it made is listed once its output is over.
    @discardableResult
    func stop(_ jobID: UUID? = nil) -> Bool {
        guard let job = working(jobID), let process else {
            logger.notice("Stop: no job is running")
            return false
        }
        update(job.id) { $0.end(as: .stopped) }
        folderWatch.stop()
        process.stop()
        log.stopped(process)
        return true
    }

    func send(_ message: String, to jobID: UUID? = nil) async -> JobAsk.Outcome {
        guard let job = working(jobID), let process, process.canTakeMessages else {
            logger.notice("A message for the job was not passed on: no job is running")
            return .noJobRunning
        }
        do {
            try await process.send(message: message)
        } catch is CancellationError {
            logger.notice("A message for the job was not sent: the question was stopped")
            return .cancelled
        } catch {
            logger.error("A message for the job could not be passed on (\((error as NSError).code, privacy: .public))")
            return .notDelivered
        }
        logger.notice("A message was passed to the job: \(message.count, privacy: .public) characters")
        update(job.id) { $0.messages.append(message) }
        return .done
    }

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

    // At quit the job's process is ended, so no job outlives Umi.
    func stopAtQuit() {
        following?.cancel()
        folderWatch.stop()
        guard let process else { return }
        process.stop()
        log.stoppedAtQuit(process)
    }

    private func launch(_ request: JobRequest, offering files: [JobUserFile], fromChat chatID: UUID) async -> JobStart {
        let id = UUID()
        let prepared: (launch: JobLaunch, copies: [JobFileCopies.Copy])
        switch await runner.prepare(jobID: id, copying: request.fileNames, from: files) {
        case .success(let folder): prepared = folder
        case .failure(let refusal): return log.notStarted(refusal)
        }
        let launch = prepared.launch
        let task = JobInstructions.taskNaming(prepared.copies, after: request.task)
        guard !Task.isCancelled else {
            logger.notice("No job started: the question was stopped while its folder was made")
            await runner.removeUnusedFolder(jobID: id)
            return .cancelled
        }
        // Built right before the job launches, after its files are copied: a running job keeps what it started with.
        let firstMessage = JobInstructions.firstMessage(task: task, memory: memory.jobText())
        let process = JobProcess(launch: launch)
        do {
            try process.run()
        } catch {
            logger.error("No job started: Claude could not be started (\((error as NSError).code, privacy: .public))")
            await runner.removeUnusedFolder(jobID: id)
            return .refused(.couldNotStart)
        }
        folderWatch.stop()
        self.process = process
        log.started(launch, process: process, jobID: id, chatID: chatID)
        let lines: AsyncStream<String>
        do {
            lines = try await process.send(task: firstMessage)
        } catch {
            process.stop()
            if self.process === process {
                self.process = nil
            }
            logger.error("No job started: the task could not be sent (\((error as NSError).code, privacy: .public))")
            await runner.removeUnusedFolder(jobID: id)
            return .refused(.couldNotStart)
        }
        var job = Job(id: id, name: request.name, task: task, startedAt: .now, chatID: chatID)
        job.copiedFileNames = prepared.copies.map(\.name)
        all.insert(job, at: 0)
        startedSinceLaunch.insert(id)
        savedJobs.save(all[0])
        folderWatch.start(jobID: id) { [weak self] files in
            self?.setFiles(files, jobID: id, whileWorking: true)
        }
        following = Task { [weak self] in
            await self?.follow(lines, of: process, jobID: id)
        }
        return .started(request)
    }

    private func follow(_ lines: AsyncStream<String>, of process: JobProcess, jobID: UUID) async {
        var ending = JobEnding()
        for await line in lines {
            guard !Task.isCancelled else { return }
            read(JobStreamEvent(line: line), of: process, jobID: jobID, ending: &ending)
        }
        guard !Task.isCancelled else { return }
        logger.notice("The job's output ended")
        // The report is written before the result, so it is there once the output has ended.
        let files = await runner.listedFiles(jobID: jobID)
        if let result = ending.result {
            let hasReport = files.contains { $0.name == JobInstructions.reportName && $0.kind == .document }
            logger.notice("The job's folder holds report.md: \(hasReport, privacy: .public)")
            end(jobID, as: hasReport ? .done(result: result) : .failed(.noReport))
        }
        end(jobID, as: .failed(ending.failure ?? .endedEarly))
        setFiles(files, jobID: jobID)
        // A stopped job may still be ending after a newer job started; the process and the watch are then the newer
        // job's.
        if self.process === process {
            self.process = nil
            folderWatch.stop()
        }
        if let job = job(jobID) {
            settledContinuation.yield(job)
        }
    }

    private func read(_ event: JobStreamEvent, of process: JobProcess, jobID: UUID, ending: inout JobEnding) {
        switch event {
        case let .started(model, apiKeySource, tools):
            log.claudeStarted(model: model, apiKeySource: apiKeySource, tools: tools)
        case let .toolCalls(names, checklist):
            log.called(names)
            if let checklist {
                updateSteps(JobStep.steps(inChecklist: checklist), jobID: jobID)
            }
        case .apiError(let error):
            logger.error("The job's Claude reported an error: \(String(describing: error), privacy: .public)")
            ending.failure = error
        case .connectionLost:
            logger.error("The job's Claude could not reach its server, so the job stops")
            end(jobID, as: .failed(.noInternet))
            process.stop()
        case let .finished(result, refusedTools):
            log.refused(refusedTools)
            ending.result = JobEnding.oneLine(result)
            process.endInput()
        case .failed(let refusedTools):
            log.refused(refusedTools)
            end(jobID, as: .failed(ending.failure ?? .claudeError))
            process.endInput()
        case .other:
            break
        }
    }

    private func updateSteps(_ steps: [JobStep], jobID: UUID) {
        guard let job = job(jobID), job.isWorking else { return }
        update(jobID) { $0.steps = steps }
        let done = steps.count { $0.isDone }
        logger.notice("The job's checklist: \(done, privacy: .public) of \(steps.count, privacy: .public) steps done")
    }

    private func end(_ jobID: UUID, as state: Job.State) {
        guard var job = job(jobID), job.isWorking else { return }
        job.end(as: state)
        update(jobID) { [job] in $0 = job }
        switch state {
        case .working, .stopped:
            return
        case .done:
            logger.notice("The job is done")
        case .failed(let failure):
            logger.error("The job did not finish: \(String(describing: failure), privacy: .public)")
        }
        endingContinuation.yield(job)
    }

    // The listing made while a job works is taken only then, so one that comes late never replaces the one made at
    // its end.
    private func setFiles(_ files: [JobFile], jobID: UUID, whileWorking: Bool = false) {
        guard let job = job(jobID), job.isWorking == whileWorking, job.files != files else { return }
        update(jobID) { $0.files = files }
    }

    // A job's own page names its job, so its Stop or message never reaches another one; the brain names none.
    private func working(_ jobID: UUID?) -> Job? {
        guard let job = shown, job.isWorking, jobID == nil || jobID == job.id else { return nil }
        return job
    }

    private func update(_ jobID: UUID, _ change: (inout Job) -> Void) {
        guard let index = all.firstIndex(where: { $0.id == jobID }) else { return }
        change(&all[index])
        savedJobs.save(all[index])
    }
}

// What the job's stream said about how it ended, read once its output is over.
private struct JobEnding {
    var failure: JobFailure?
    var result: String?

    // The job ends with a sentence for the voice; any text before it is not that line.
    static func oneLine(_ result: String) -> String {
        let lines = result.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }
        return lines.last { !$0.isEmpty } ?? "The report is in the job's folder."
    }
}
