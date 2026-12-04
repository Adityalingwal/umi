import Foundation
import OSLog

// Carrying a job on from where it stopped, and deleting a job with its chat.
extension Jobs {
    // Words for a job. A working job takes them in at its next step. A job that has ended, or whose result is in and
    // is ending, is woken with them instead: they are never dropped, nor answered with "no job is running". A job
    // that waits for the internet or for Umi's retry has no process to take them and is not ended: Umi says a job is
    // running, and the words are not passed on.
    func send(_ message: String, to jobID: UUID? = nil) async -> JobAsk.Outcome {
        if let job = working(jobID), let process, process.canTakeMessages,
           let outcome = await pass(message, to: job, through: process) {
            return outcome
        }
        guard let id = jobID ?? shown?.id else {
            logger.notice("A message for the job was not passed on: no job is running")
            return .noJobRunning
        }
        await settle(id)
        guard !Task.isCancelled else {
            logger.notice("A message for the job was not passed on: the question was stopped")
            return .cancelled
        }
        switch await wake(id, because: .words(message)) {
        case .woke: return .woke
        case .refused(let refusal): return .wakeRefused(refusal)
        case .cannotBeWoken: return .noJobRunning
        case .cancelled: return .cancelled
        }
    }

    // Carries a job on from where it stopped. The one way in: talk, "Try again", Umi opening, the internet coming back
    // and Umi's own retry all use it, and none starts a new job. The user's words are the job's first new message;
    // for the rest Umi sends one short fixed line.
    func wake(_ jobID: UUID, because reason: JobCarryOn) async -> JobWake {
        guard let job = job(jobID), job.keepsConversation else {
            logger.notice("No job woken: it keeps no conversation")
            return .cannotBeWoken
        }
        guard canCarryOn(jobID, because: reason), !isStarting else {
            logger.notice("No job woken: a job is running")
            return .refused(.jobRunning)
        }
        isStarting = true
        defer { isStarting = false }
        await settle(jobID)
        if let refusal = await runner.refusal() {
            return .refused(log.notWoken(refusal))
        }
        guard !Task.isCancelled, self.job(jobID) != nil, stillOwed(jobID, to: reason) else {
            logger.notice("No job woken: the question was stopped, or the job was deleted or stopped")
            return .cancelled
        }
        let launch: JobLaunch
        do {
            launch = try await runner.wakeLaunch(jobID: jobID)
        } catch {
            logger.error("No job woken: Claude could not be prepared (\((error as NSError).code, privacy: .public))")
            return await isDeleted(jobID) ? .cancelled : .refused(.couldNotStart)
        }
        guard !(await isDeleted(jobID)) else { return .cancelled }
        let first = launch.isResuming ? reason.firstMessage : JobInstructions.firstMessage(
            task: JobInstructions.startingOver(task: job.task, words: reason.words), memory: memory.jobText()
        )
        let mayStart = { !Task.isCancelled && self.mayStart(jobID, because: reason) }
        guard let (process, lines) = await begin(
            launch, firstMessage: first, jobID: jobID, chatID: job.chatID, mayStart: mayStart
        ) else {
            return await notStarted(jobID, mayStart: mayStart)
        }
        guard self.job(jobID) != nil else {
            logger.notice("The woken job was deleted meanwhile, so its process is ended")
            await abandon(process, lines)
            await runner.deleteFiles(jobID: jobID)
            return .cancelled
        }
        guard stillOwed(jobID, to: reason) else {
            logger.notice("The woken job was stopped meanwhile, so its process is ended")
            await abandon(process, lines)
            return .cancelled
        }
        log.woke(jobID, resuming: launch.isResuming, because: reason)
        update(jobID) { $0.carryOn(because: reason) }
        follow(lines, of: process, jobID: jobID)
        return .woke
    }

    // Nothing started: cancelled when the job was deleted or stopped, or Umi is quitting; refused otherwise.
    private func notStarted(_ jobID: UUID, mayStart: () -> Bool) async -> JobWake {
        if await isDeleted(jobID) || !mayStart() {
            logger.notice("No job woken: it was stopped, or Umi is quitting, before its process started")
            return .cancelled
        }
        return .refused(.couldNotStart)
    }

    // One job runs at a time. Words and "Try again" need none running; Umi's own carry-ons are for the job that is
    // itself waiting, with no process, and for no other.
    private func canCarryOn(_ jobID: UUID, because reason: JobCarryOn) -> Bool {
        guard let running = runningJob else { return true }
        return !reason.isUsers && running.id == jobID && process == nil
    }

    // Umi's own carry-on is owed only while the job still waits: a Stop meanwhile ends it for good. None is owed once
    // Quit has begun.
    private func stillOwed(_ jobID: UUID, to reason: JobCarryOn) -> Bool {
        !isQuitting && (reason.isUsers || job(jobID)?.isRunning == true)
    }

    // Checked right before the process starts: the job is still there and still owed this carry-on.
    private func mayStart(_ jobID: UUID, because reason: JobCarryOn) -> Bool {
        job(jobID) != nil && stillOwed(jobID, to: reason)
    }

    private func abandon(_ process: JobProcess, _ lines: AsyncStream<String>) async {
        process.stop()
        for await _ in lines {}
        if self.process === process {
            self.process = nil
        }
    }

    // A job deleted while it was being woken: the folder the wake made again is removed, so nothing of it is left.
    private func isDeleted(_ jobID: UUID) async -> Bool {
        guard job(jobID) == nil else { return false }
        logger.notice("The job was deleted while it was being woken")
        await runner.deleteFiles(jobID: jobID)
        return true
    }

    // The job's folder and its conversation go with its chat; a job that was working is stopped first.
    func delete(ofChat chatID: UUID) async {
        for job in all where job.chatID == chatID && job.keepsConversation {
            await remove(job.id)
        }
    }

    func deleteAll() async {
        for job in all where job.chatID != nil && job.keepsConversation {
            await remove(job.id)
        }
    }

    // Nil when the job's input closed meanwhile, which means its result is in and it is ending.
    private func pass(_ message: String, to job: Job, through process: JobProcess) async -> JobAsk.Outcome? {
        do {
            try await process.send(message: message)
        } catch is CancellationError {
            logger.notice("A message for the job was not sent: the question was stopped")
            return .cancelled
        } catch {
            guard process.canTakeMessages else { return nil }
            logger.error("A message for the job could not be passed on (\((error as NSError).code, privacy: .public))")
            return .notDelivered
        }
        logger.notice("A message was passed to the job: \(message.count, privacy: .public) characters")
        update(job.id) { $0.messages.append(message) }
        return .done
    }

    // Once the job's earlier run has ended, its output over and its conversation kept.
    private func settle(_ jobID: UUID) async {
        await runs[jobID]?.value
    }

    private func remove(_ jobID: UUID) async {
        if working(jobID) != nil {
            stop(jobID)
        }
        await settle(jobID)
        drop(jobID)
        await savedJobs.written()
        await runner.deleteFiles(jobID: jobID)
    }
}
