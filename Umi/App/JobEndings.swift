// What happens when a job ends: the banner and the spoken line, and the job's line in the chat it was started from.
enum JobEndings {
    static func follow(
        _ jobs: Jobs,
        into conversation: Conversation,
        notchPanel: NotchPanel?,
        speech: JobEndSpeech
    ) async {
        await withDiscardingTaskGroup { group in
            group.addTask {
                await announceEndings(of: jobs, notchPanel: notchPanel, speech: speech)
            }
            group.addTask {
                await writeJobLines(of: jobs, into: conversation)
            }
        }
    }

    // The banner shows at once; the line waits until no one is speaking.
    private static func announceEndings(of jobs: Jobs, notchPanel: NotchPanel?, speech: JobEndSpeech) async {
        for await job in jobs.endings {
            notchPanel?.jobEnded(job)
            if let line = JobEndLine.text(for: job) {
                speech.say(line)
            }
        }
    }

    // Once a job's output is over, its line goes into the chat with a chip for each file it made; the copies of the
    // user's files it was given are not among them.
    private static func writeJobLines(of jobs: Jobs, into conversation: Conversation) async {
        for await job in jobs.settled {
            guard let line = JobEndLine.written(for: job) else { continue }
            await conversation.addJobLine(
                line, madeFiles: MadeFiles(jobID: job.id, names: job.madeFiles.map(\.name)), toChat: job.chatID
            )
        }
    }
}
