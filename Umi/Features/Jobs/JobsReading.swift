import Foundation
import OSLog

// Reading a job's output until it is over, and what the output says.
extension Jobs {
    // The folder is watched and the output read until it is over, in a task of the job's own.
    func follow(_ lines: AsyncStream<String>, of process: JobProcess, jobID: UUID) {
        folderWatch.start(jobID: jobID) { [weak self] files in
            self?.setFiles(files, jobID: jobID, whileWorking: true)
        }
        runs[jobID] = Task { [weak self] in
            await self?.read(lines, of: process, jobID: jobID)
        }
    }

    private func read(_ lines: AsyncStream<String>, of process: JobProcess, jobID: UUID) async {
        var ending = JobEnding()
        let silence = JobSilenceWatch(limit: silenceLimit)
        for await line in lines {
            silence.disarm()
            guard !Task.isCancelled else { return }
            handle(JobStreamEvent(line: line), of: process, ending: &ending, silence: silence, jobID: jobID)
        }
        silence.disarm()
        guard !Task.isCancelled else { return }
        logger.notice("The job's output ended")
        await runner.keepConversation(jobID: jobID)
        // The report is written before the result, so it is there once the output has ended.
        let files = await runner.listedFiles(jobID: jobID)
        let hasReport = files.contains { $0.name == JobInstructions.reportName && $0.kind == .document }
        if ending.result != nil {
            logger.notice("The job's folder holds report.md: \(hasReport, privacy: .public)")
        }
        finish(jobID, ending.outcome(
            hasReport: hasReport, silenceEndedIt: silence.hasEndedTheProcess, internetSaysUp: internet.saysUp
        ))
        setEndedFiles(files, jobID: jobID)
        // A stopped job may still be ending after a newer job started; the process and the watch are then the newer
        // job's.
        if self.process === process {
            self.process = nil
            folderWatch.stop()
        }
        runs[jobID] = nil
        if let job = job(jobID) {
            settledContinuation.yield(job)
        }
    }

    private func handle(
        _ event: JobStreamEvent,
        of process: JobProcess,
        ending: inout JobEnding,
        silence: JobSilenceWatch,
        jobID: UUID
    ) {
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
        case .noResponseRetry:
            silence.arm(process)
        case let .finished(result, refusedTools):
            log.refused(refusedTools)
            ending.result = JobEnding.oneLine(result)
            process.endInput()
        case let .failed(refusedTools, failure):
            log.refused(refusedTools)
            ending.noteErrorResult(failure)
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
}
