import Foundation
import Observation
import OSLog

// Owns the jobs, saved ones included: the answer that asked for one may end or be stopped while the job goes on.
@Observable
final class Jobs {
    // Newest first, in the order they were started: a job that is woken keeps its place.
    private(set) var all: [Job] = []
    @ObservationIgnored let endings: AsyncStream<Job>
    // Every job once its output is over, stopped ones too, with the files it left.
    @ObservationIgnored let settled: AsyncStream<Job>
    @ObservationIgnored private let endingContinuation: AsyncStream<Job>.Continuation
    @ObservationIgnored let settledContinuation: AsyncStream<Job>.Continuation
    @ObservationIgnored let runner: ClaudeJobRunner
    @ObservationIgnored let opener: JobFileOpener
    @ObservationIgnored let memory: MemoryStore
    @ObservationIgnored let savedJobs: SavedJobs
    @ObservationIgnored let folderWatch: JobFolderWatch
    @ObservationIgnored let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Umi", category: "Jobs")
    @ObservationIgnored let log = JobLog()
    @ObservationIgnored var isStarting = false
    // The process of the run that began last; a run's own task follows it until its output is over.
    @ObservationIgnored var process: JobProcess?
    @ObservationIgnored var runs: [UUID: Task<Void, Never>] = [:]
    // Umi's own retry of a job, waiting its few seconds; stopping or deleting the job cancels it.
    @ObservationIgnored var retries: [UUID: Task<Void, Never>] = [:]
    @ObservationIgnored var internet = InternetSignal()
    @ObservationIgnored var internetFollowing: Task<Void, Never>?
    @ObservationIgnored let silenceLimit: Duration
    // Set as Quit begins: from then on no job starts or is carried on.
    @ObservationIgnored var isQuitting = false

    init(
        runner: ClaudeJobRunner,
        opener: JobFileOpener,
        records: JobRecords,
        memory: MemoryStore,
        silenceLimit: Duration = JobSilenceWatch.defaultLimit
    ) {
        self.runner = runner
        self.opener = opener
        self.memory = memory
        self.silenceLimit = silenceLimit
        savedJobs = SavedJobs(records: records)
        folderWatch = JobFolderWatch(runner: runner)
        (endings, endingContinuation) = AsyncStream.makeStream(of: Job.self)
        (settled, settledContinuation) = AsyncStream.makeStream(of: Job.self)
    }

    // The running job, or the newest one.
    var shown: Job? {
        runningJob ?? all.first
    }

    // Working now, waiting for Umi's retry included: the notch says Working. A job waiting for the internet is not
    // working, so the notch shows nothing for it.
    var isWorking: Bool {
        all.contains { $0.isWorking }
    }

    // Working, or waiting for the internet or for the retry: the one job that runs, so no other starts or wakes.
    var hasRunningJob: Bool {
        runningJob != nil
    }

    func job(_ jobID: UUID) -> Job? {
        all.first { $0.id == jobID }
    }

    // The jobs that keep their conversation, so the brain can wake them; a saved job from before is never sent
    // anywhere. Newest first.
    var toldToQuestions: [Job] {
        all.filter(\.keepsConversation)
    }

    // Runs once, before any question is taken, so the saved jobs are older than any job started after it. A job that
    // Umi quit on may have left its conversation in Claude's place; it is moved into the job's folder here.
    func load() async {
        let saved = await savedJobs.read()
        all.append(contentsOf: saved)
        for job in saved where job.keepsConversation {
            await runner.keepConversation(jobID: job.id)
        }
    }

    func saved() async {
        await savedJobs.written()
    }

    // The job gets a copy of only the files its request names, out of the files the question was asked with.
    func start(_ request: JobRequest, offering offered: [JobUserFile], fromChat chatID: UUID) async -> JobStart {
        log.asked(request, offeredCount: offered.count)
        guard !hasRunningJob, !isStarting else {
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
    // Its process ends after it, and what it made is listed once its output is over. A job waiting for the internet
    // or for Umi's retry has no process; its wait ends with it.
    @discardableResult
    func stop(_ jobID: UUID? = nil) -> Bool {
        guard let job = working(jobID) else {
            logger.notice("Stop: no job is running")
            return false
        }
        retries[job.id]?.cancel()
        retries[job.id] = nil
        update(job.id) { $0.end(as: .stopped) }
        guard let process else {
            logger.notice("The job was stopped while it waited")
            settledContinuation.yield(self.job(job.id) ?? job)
            return true
        }
        folderWatch.stop()
        process.stop()
        log.stopped(process)
        return true
    }

    // Quit begins while its saves are still awaited: no carry-on starts from here, and a pending retry or wait is over.
    func quitBegins() {
        isQuitting = true
        retries.values.forEach { $0.cancel() }
        internetFollowing?.cancel()
    }

    // At quit the job's process is ended, so no job outlives Umi. A job that was working or waiting carries on when
    // Umi opens.
    func stopAtQuit() {
        runs.values.forEach { $0.cancel() }
        retries.values.forEach { $0.cancel() }
        internetFollowing?.cancel()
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
        guard let (process, lines) = await begin(launch, firstMessage: firstMessage, jobID: id, chatID: chatID) else {
            await runner.removeUnusedFolder(jobID: id)
            return .refused(.couldNotStart)
        }
        var job = Job(id: id, name: request.name, task: task, startedAt: .now, chatID: chatID)
        job.copiedFileNames = prepared.copies.map(\.name)
        job.keepsConversation = true
        job.isOfThisLaunch = true
        all.insert(job, at: 0)
        savedJobs.save(all[0])
        follow(lines, of: process, jobID: id)
        return .started(request)
    }

    // Starts the job's process and gives it its first message; nil when it could not, with nothing left running.
    func begin(
        _ launch: JobLaunch,
        firstMessage: String,
        jobID: UUID,
        chatID: UUID?,
        mayStart: () -> Bool = { true }
    ) async -> (JobProcess, AsyncStream<String>)? {
        guard mayStart() else {
            logger.notice("No job started: it may no longer start")
            return nil
        }
        let process = JobProcess(launch: launch)
        do {
            try process.run()
        } catch {
            logger.error("No job started: Claude could not be started (\((error as NSError).code, privacy: .public))")
            return nil
        }
        folderWatch.stop()
        self.process = process
        log.started(launch, process: process, jobID: jobID, chatID: chatID)
        do {
            return (process, try await process.send(task: firstMessage))
        } catch {
            process.stop()
            if self.process === process {
                self.process = nil
            }
            logger.error("No job started: the task could not be sent (\((error as NSError).code, privacy: .public))")
            return nil
        }
    }

    func end(_ jobID: UUID, as state: Job.State) {
        guard var job = job(jobID), job.isRunning else { return }
        job.end(as: state)
        update(jobID) { [job] in $0 = job }
        switch state {
        case .working, .waitingForInternet, .stopped:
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
    func setFiles(_ files: [JobFile], jobID: UUID, whileWorking: Bool = false) {
        guard let job = job(jobID), job.isWorking == whileWorking, job.files != files else { return }
        update(jobID) { $0.files = files }
    }

    // The listing made when a run's output is over is kept whatever comes next (a wait, Umi's retry or the end), so a
    // job stopped while it waits shows the files it made.
    func setEndedFiles(_ files: [JobFile], jobID: UUID) {
        guard let job = job(jobID), job.files != files else { return }
        update(jobID) { $0.files = files }
    }

    var runningJob: Job? {
        all.first { $0.isRunning }
    }

    // A job's own page names its job, so its Stop or message never reaches another one; the brain names none.
    func working(_ jobID: UUID?) -> Job? {
        guard let job = runningJob, jobID == nil || jobID == job.id else { return nil }
        return job
    }

    func drop(_ jobID: UUID) {
        all.removeAll { $0.id == jobID }
    }

    func update(_ jobID: UUID, _ change: (inout Job) -> Void) {
        guard let index = all.firstIndex(where: { $0.id == jobID }) else { return }
        change(&all[index])
        savedJobs.save(all[index])
    }
}
