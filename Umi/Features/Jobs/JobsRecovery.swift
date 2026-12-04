import Foundation
import OSLog

// A job that breaks gets back up: it waits for the internet, Umi carries it on once by itself, or it ends and waits
// for the user. Every carry-on goes through `wake`.
extension Jobs {
    // Umi's own retry waits a few seconds first.
    static let retryDelay = Duration.seconds(5)

    // The one place a run's end is decided: done, or one of wait, retry and end, all read in the same step so no
    // change of the Mac's network status falls between the job stopping and its wait being kept.
    func finish(_ jobID: UUID, _ outcome: JobEnding.Outcome) {
        switch outcome {
        case .done(let result):
            end(jobID, as: .done(result: result))
        case .failed(let failure):
            decide(jobID, after: failure)
        }
    }

    private func decide(_ jobID: UUID, after failure: JobFailure) {
        guard var job = job(jobID), job.isWorking else { return }
        let next = job.decide(after: failure, internetSaysUp: internet.saysUp)
        switch next {
        case .end:
            end(jobID, as: .failed(failure))
        case .waitForInternet:
            job.state = .waitingForInternet
            update(jobID) { [job] in $0 = job }
            logger.notice("The job waits for the internet")
        case .retry:
            update(jobID) { [job] in $0 = job }
            logger.notice("The job did not finish (\(String(describing: failure), privacy: .public)): Umi retries once")
            scheduleRetry(jobID)
        }
    }

    private func scheduleRetry(_ jobID: UUID) {
        retries[jobID]?.cancel()
        retries[jobID] = Task { [weak self] in
            do {
                try await Task.sleep(for: Self.retryDelay)
            } catch {
                return
            }
            await self?.retry(jobID)
        }
    }

    // The task's handle stays until the carry-on has started or been refused, so Stop cancels it at any point.
    private func retry(_ jobID: UUID) async {
        defer { retries[jobID] = nil }
        guard job(jobID)?.isWorking == true, !isQuitting else { return }
        await carryOn(jobID, because: .retry)
    }

    // Umi carries a job on by itself. A job that cannot be started ends here with its reason; left as it was, it
    // would stay the running job for ever.
    private func carryOn(_ jobID: UUID, because reason: JobCarryOn) async {
        switch await wake(jobID, because: reason) {
        case .woke, .cancelled, .cannotBeWoken, .refused(.jobRunning):
            return
        case .refused(let refusal):
            end(jobID, as: .failed(refusal == .claudeNotSignedIn ? .notSignedIn : .claudeError))
            if let job = job(jobID) {
                settledContinuation.yield(job)
            }
        }
    }

    // The explicit start, from the owner, after the saved jobs are read: the Mac's network status is followed until
    // Umi quits. A job that was working or waiting when Umi quit waits for the internet; the first status, when it
    // says the internet is there, carries it on, and so does every later change from no internet to internet.
    func followInternet(_ updates: AsyncStream<Bool>) {
        internetFollowing?.cancel()
        internetFollowing = Task { [weak self] in
            for await isUp in updates {
                await self?.internetChanged(to: isUp)
            }
        }
    }

    private func internetChanged(to isUp: Bool) async {
        let change = internet.receive(isUp)
        logger.notice("The Mac's network status: \(String(describing: change), privacy: .public)")
        switch change {
        case .first(isUp: true):
            await carryOnWaiting(because: .opening)
        case .cameBack:
            await carryOnWaiting(because: .internetBack)
        case .first(isUp: false), .wentAway, .repeated:
            return
        }
    }

    private func carryOnWaiting(because reason: JobCarryOn) async {
        guard let waiting = all.first(where: { $0.state == .waitingForInternet }) else { return }
        await carryOn(waiting.id, because: reason)
    }

    // The card's "Try again": a job that did not finish carries on from where it stopped.
    func tryAgain(_ jobID: UUID) async {
        guard job(jobID)?.canTryAgain == true else {
            logger.notice("Try again: that job did not finish, or cannot be carried on")
            return
        }
        _ = await wake(jobID, because: .tryAgain)
    }
}
