import OSLog

struct BrainReading {
    private let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Umi", category: "Turn")
    private let brain: any Brain
    private let jobs: Jobs
    private let conversation: Conversation
    private let board: Board
    private let follower: VoiceFollower
    private let files: GivenFiles
    private let stopped: (any Error, SpokenAnswer, AskedQuestion) -> Void

    init(
        brain: BrainWithJobs,
        conversation: Conversation,
        board: Board,
        follower: VoiceFollower,
        files: GivenFiles,
        stopped: @escaping (any Error, SpokenAnswer, AskedQuestion) -> Void
    ) {
        self.brain = brain.brain
        jobs = brain.jobs
        self.conversation = conversation
        self.board = board
        self.follower = follower
        self.files = files
        self.stopped = stopped
    }

    func answer(
        _ text: String,
        to question: AskedQuestion,
        picture: Task<ScreenPicture, any Error>,
        voice: SpokenAnswer,
        pointing: Pointing?
    ) async {
        let reading = await files.read(question.files)
        let screen: ScreenPicture
        do {
            screen = try await picture.value
            try Task.checkCancellation()
        } catch is CancellationError {
            return
        } catch {
            guard !Task.isCancelled else { return }
            pointing?.stop()
            stopped(error, voice, question)
            await follower.followToEnd(voice, pointing: nil)
            return
        }
        files.use(reading, for: question.id)
        let given = files.files(for: question.id, hasAnswer: conversation.hasAnswer)
        let givenFiles = given.map(\.file)
        let brainQuestion = BrainQuestion(
            text: text,
            screenJPEG: screen.jpegData,
            screenWidth: screen.width,
            screenHeight: screen.height,
            earlierExchanges: conversation.exchanges,
            boardBrief: board.brief,
            jobBrief: jobs.brief,
            userMark: question.mark.flatMap { mark in
                UserMark(places: mark.picturePlaces(width: screen.width, height: screen.height))
            },
            givenFiles: givenFiles
        )
        let hasMark = brainQuestion.userMark != nil
        logger.notice("The question goes to the brain with the user's mark: \(hasMark, privacy: .public)")
        files.logSent(givenFiles)
        let line = UmiLine.cannotRead(reading?.cannotRead ?? [], anyRead: !(reading?.given.isEmpty ?? true))
        let start = AnswerStart(picture: screen, line: line, filesForJob: given.map(\.forJob))
        if let line {
            voice.speak(line)
        }
        let answer = brain.answer(brainQuestion)
        await withDiscardingTaskGroup { group in
            group.addTask { await send(answer, for: question, to: voice, pointing: pointing, from: start) }
            group.addTask { await follower.follow(voice, pointing: pointing) }
        }
        guard voice.isSilent, !Task.isCancelled else { return }
        follower.endWithoutVoice(pointing: pointing)
    }

    // A question that got no answer gives its files back and leaves the follow-up files as they were.
    func end(_ question: AskedQuestion) {
        files.end(question.id, isAnswered: conversation.endAnswer(to: question.id))
    }

    private func send(
        _ answer: AsyncThrowingStream<String, any Error>,
        for question: AskedQuestion,
        to voice: SpokenAnswer,
        pointing: Pointing?,
        from start: AnswerStart
    ) async {
        let conversation = conversation
        var reader = AnswerReader(
            voice: voice,
            pointing: pointing,
            picture: start.picture,
            board: board,
            jobs: jobs,
            filesForJob: start.filesForJob
        ) { text, sources in
            conversation.writeAnswer(start.shown(text), sources: sources, to: question.id)
        }
        defer {
            conversation.writeAnswer(start.shown(reader.arrivedText), sources: reader.sources, to: question.id)
        }
        do {
            try await reader.read(answer)
        } catch is CancellationError {
            return
        } catch {
            guard !Task.isCancelled else { return }
            pointing?.stop()
            stopped(error, voice, question)
        }
    }
}

private struct AnswerStart {
    let picture: ScreenPicture
    // Umi's own line about a file it cannot read, said before the brain's answer and kept in front of it.
    let line: String?
    // The files the question is asked with, so a job its answer starts can get a copy of those it names.
    let filesForJob: [JobUserFile]

    func shown(_ answer: String) -> String {
        guard let line else { return answer }
        return answer.isEmpty ? line : line + " " + answer
    }
}
