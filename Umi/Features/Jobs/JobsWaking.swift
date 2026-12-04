import Foundation
import OSLog

// Carrying a job that has ended on, and deleting a job with its chat.
extension Jobs {
    // Words for a job. A working job takes them in at its next step. A job that has ended, or whose result is in and
    // is ending, is woken with them instead: they are never dropped, nor answered with "no job is running".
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
        switch await wake(id, saying: message) {
        case .woke: return .woke
        case .refused(let refusal): return .wakeRefused(refusal)
        case .cannotBeWoken: return .noJobRunning
        case .cancelled: return .cancelled
        }
    }

    // Carries a job that has ended on from where it stopped, with the user's words as its first new message. The one
    // way in: talk uses it, and so will every other way a job is carried on.
    func wake(_ jobID: UUID, saying words: String) async -> JobWake {
        guard let job = job(jobID), job.keepsConversation else {
            logger.notice("No job woken: it keeps no conversation")
            return .cannotBeWoken
        }
        guard !isWorking, !isStarting else {
            logger.notice("No job woken: a job is running")
            return .refused(.jobRunning)
        }
        isStarting = true
        defer { isStarting = false }
        await settle(jobID)
        if let refusal = await runner.refusal() {
            return .refused(log.notWoken(refusal))
        }
        guard !Task.isCancelled, self.job(jobID) != nil else {
            logger.notice("No job woken: the question was stopped or the job was deleted")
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
        let first = launch.isResuming ? words : JobInstructions.firstMessage(
            task: JobInstructions.startingOver(task: job.task, words: words), memory: memory.jobText()
        )
        guard let (process, lines) = await begin(launch, firstMessage: first, jobID: jobID, chatID: job.chatID) else {
            return await isDeleted(jobID) ? .cancelled : .refused(.couldNotStart)
        }
        guard self.job(jobID) != nil else {
            logger.notice("The woken job was deleted meanwhile, so its process is ended")
            process.stop()
            for await _ in lines {}
            if self.process === process {
                self.process = nil
            }
            await runner.deleteFiles(jobID: jobID)
            return .cancelled
        }
        log.woke(jobID, resuming: launch.isResuming)
        update(jobID) { $0.wake(saying: words) }
        follow(lines, of: process, jobID: jobID)
        return .woke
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
