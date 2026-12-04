import OSLog

struct BrainReading {
    private let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Umi", category: "Turn")
    private let brain: any Brain
    private let jobs: Jobs
    private let builds: ModelBuilds
    private let conversation: Conversation
    private let memory: MemoryStore
    private let offers: MemoryOffers
    private let board: Board
    private let follower: VoiceFollower
    private let files: GivenFiles
    private let documentReader = GivenFileReader()
    private let stopped: (any Error, SpokenAnswer, AskedQuestion) -> Void

    init(
        brain: BrainWithJobs,
        builds: ModelBuilds,
        conversation: Conversation,
        memory: MemoryStore,
        offers: MemoryOffers,
        board: Board,
        follower: VoiceFollower,
        files: GivenFiles,
        stopped: @escaping (any Error, SpokenAnswer, AskedQuestion) -> Void
    ) {
        self.brain = brain.brain
        jobs = brain.jobs
        self.builds = builds
        self.conversation = conversation
        self.memory = memory
        self.offers = offers
        self.board = board
        self.follower = follower
        self.files = files
        self.stopped = stopped
    }

    // The name and the new chat the answer asked for, used only when the question ends with a kept exchange.
    func answer(
        _ text: String,
        to question: AskedQuestion,
        picture: Task<ScreenPicture, any Error>,
        voice: SpokenAnswer,
        pointing: Pointing?
    ) async -> AnswerAsks {
        let reading = await files.read(question.files)
        let frontDocument = await question.frontDocument?.value
        let screen: ScreenPicture
        do {
            screen = try await picture.value
            try Task.checkCancellation()
        } catch is CancellationError {
            return AnswerAsks()
        } catch {
            guard !Task.isCancelled else { return AnswerAsks() }
            pointing?.stop()
            stopped(error, voice, question)
            await follower.followToEnd(voice, pointing: nil)
            return AnswerAsks()
        }
        files.use(reading, for: question.place)
        let context = await QuestionContext(
            for: question.place, conversation: conversation, files: files, jobs: jobs.toldToQuestions, board: board,
            builds: builds.building(inChat: question.place.chatID)
        )
        guard !Task.isCancelled else { return AnswerAsks() }
        // The block is built here, once, from the notes as they are now; the version says what the answer's changes
        // were made against.
        let memoryStamp = offers.stamp()
        let brainQuestion = makeBrainQuestion(
            text, for: question, screen: screen, context: context, frontDocument: frontDocument
        )
        log(brainQuestion, context: context, of: question, offering: frontDocument)
        let line = UmiLine.cannotRead(
            (reading?.cannotRead ?? []) + context.filesNotRead, anyRead: !context.files.isEmpty
        )
        let start = AnswerStart(picture: screen, line: line, context: context)
        if let line {
            voice.speak(line)
        }
        let asking = Asking(question: question, voice: voice, pointing: pointing, memoryStamp: memoryStamp)
        let asks = await withTaskGroup(of: AnswerAsks?.self) { group in
            group.addTask { await ask(brainQuestion, asking, from: start, offering: frontDocument) }
            group.addTask {
                await follower.follow(voice, pointing: pointing)
                return nil
            }
            var read: AnswerAsks?
            for await found in group where read == nil {
                read = found
            }
            return read ?? AnswerAsks()
        }
        guard voice.isSilent, !Task.isCancelled else { return asks }
        follower.endWithoutVoice(pointing: pointing)
        return asks
    }

    // A question that got no answer gives its files back and leaves the follow-up files as they were, and the name and
    // the new chat its answer asked for are not used. A request made in a chat that held nothing before it leaves that
    // chat, so its name is not used either.
    func end(_ question: AskedQuestion, asks: AnswerAsks) {
        let isAnswered = conversation.endAnswer(to: question.place)
        files.end(question.place, isAnswered: isAnswered)
        guard isAnswered else { return }
        applyMemory(asks, to: question.place)
        let staysInChat = asks.newChat.map { conversation.startChat(askedIn: question.place, $0) } ?? true
        if asks.newChat == nil {
            showNextSteps(asks.nextSteps, after: question.place)
        }
        guard staysInChat, let chatName = asks.chatName else { return }
        conversation.naming.nameByBrain(chatName, inChat: question.place.chatID)
    }

    // The follow-up questions are shown only for an answer that ended as it should and was not stopped, even while it
    // was still being said (Esc, a new question), and only while the switch is on; they are kept in memory only.
    private func showNextSteps(_ steps: [String], after question: QuestionPlace) {
        logger.notice("The answer gave \(steps.count, privacy: .public) next steps")
        guard !steps.isEmpty else { return }
        guard conversation.nextStepSwitch.isOn else {
            logger.notice("The switch is off, so the answer's next steps are not kept")
            return
        }
        guard !Task.isCancelled else {
            logger.notice("The answer was stopped, so its next steps are not shown")
            return
        }
        conversation.showNextSteps(steps, after: question)
    }

    // #108's route: the brain first gets only the front window's document's name or kind, and gets its text, or a
    // page's address, in a second ask only when its whole answer was the document-needed tag.
    // The name and the new chat come from the answer the user gets: the second ask's, else the first's.
    private func ask(
        _ brainQuestion: BrainQuestion,
        _ asking: Asking,
        from start: AnswerStart,
        offering frontDocument: FrontWindowDocument?
    ) async -> AnswerAsks {
        let picked = brain.picked()
        let first = await send(
            picked.answer(brainQuestion), asking, from: start, mayAskForDocument: frontDocument != nil, using: picked
        )
        guard first.asksForDocument, let frontDocument, !Task.isCancelled else { return first.asks }
        var again = brainQuestion
        again.asksForNextSteps = conversation.nextStepSwitch.isOn
        let line: String?
        (again.frontDocument, line) = await forSecondAsk(frontDocument)
        guard !Task.isCancelled else { return AnswerAsks() }
        if let line {
            asking.voice.speak(line)
        }
        logger.notice("The question goes to the brain again with the front window's document")
        let second = await send(
            picked.answer(again), asking, from: start.adding(line), mayAskForDocument: false, using: picked
        )
        return first.asks.after(second.asks)
    }

    // A file is read whole as a file the user gave is, with its kinds and limits (#109); one that cannot be read gets
    // Umi's own line and the question is answered from the screen. A page goes by its address, for the brain's own
    // page reading (#110).
    private func forSecondAsk(_ frontDocument: FrontWindowDocument) async -> (FrontDocument?, line: String?) {
        switch frontDocument {
        case .page(let address):
            logger.notice("The front window's web page goes to the brain by its address")
            return (.page(address), nil)
        case .file(let place):
            switch await documentReader.read(fileAt: place) {
            case .read(let file):
                logger.notice("The front window's document was read: \(file.kind.rawValue, privacy: .public)")
                return (.read(file), nil)
            case let .cannotRead(name, kind, problem):
                let reason = "\(kind.rawValue) (\(problem.rawValue))"
                logger.notice("The front window's document was not read: \(reason, privacy: .public)")
                let file = GivenFiles.CannotRead(name: name, problem: problem)
                return (nil, UmiLine.cannotRead([file], anyRead: false))
            }
        }
    }

    private func send(
        _ answer: AsyncThrowingStream<String, any Error>,
        _ asking: Asking,
        from start: AnswerStart,
        mayAskForDocument: Bool,
        using picked: any Brain
    ) async -> (asksForDocument: Bool, asks: AnswerAsks) {
        let (conversation, question, voice, pointing) = (conversation, asking.question, asking.voice, asking.pointing)
        var reader = AnswerReader(
            voice: voice,
            pointing: pointing,
            picture: start.picture,
            board: board,
            jobs: ChatJobs(jobs: jobs, chatID: question.place.chatID, told: start.jobsTold),
            filesForJob: start.filesForJob,
            mayAskForDocument: mayAskForDocument,
            models: ChatModels(
                builds: builds, place: question.place, told: start.buildsTold, conversation: conversation,
                board: board, make: picked.makeModel
            )
        ) { text, sources in
            conversation.writeAnswer(start.shown(text), sources: sources, to: question.place)
        }
        defer {
            conversation.writeAnswer(start.shown(reader.arrivedText), sources: reader.sources, to: question.place)
        }
        do {
            try await reader.read(answer)
            let asks = AnswerAsks(
                chatName: reader.chatName, newChat: reader.newChatRequest, nextSteps: reader.nextSteps,
                memoryChanges: reader.memoryChanges, memoryStamp: asking.memoryStamp
            )
            return (reader.asksForDocument, asks)
        } catch is CancellationError {
            return (false, AnswerAsks())
        } catch {
            guard !Task.isCancelled else { return (false, AnswerAsks()) }
            pointing?.stop()
            stopped(error, voice, question)
            return (false, AnswerAsks())
        }
    }
}

// In its own extension, so the struct's body stays within SwiftLint's length limit.
extension BrainReading {
    // The memory changes of an answer that ended as it should: not one that was stopped, even while it was still being
    // said, and not one asked before a removal, an edit, "Clear all" or the switch. The lines go under the answer.
    private func applyMemory(_ asks: AnswerAsks, to question: QuestionPlace) {
        guard !asks.memoryChanges.isEmpty else { return }
        guard !Task.isCancelled else {
            logger.notice("The answer was stopped, so its memory changes are not made")
            return
        }
        guard let stamp = asks.memoryStamp, let version = stamp.version, memory.isOn, memory.version == version else {
            logger.notice("Memory changed or was off while the answer ran, so its memory changes are not made")
            return
        }
        let applied = memory.apply(asks.memoryChanges)
        conversation.keepMemoryLines(applied.lines, underAnswerTo: question)
        guard let offer = memory.card(from: asks.memoryChanges, applied: applied) else { return }
        // A removal this answer made moved the version on, so the card is judged from here.
        let afterAnswer = MemoryOffers.Stamp(version: memory.version, turnStarts: stamp.turnStarts)
        offers.show(offer, stamp: afterAnswer) { [conversation] lines in
            conversation.keepMemoryLines(lines, underAnswerTo: question, addingToThoseKept: true)
        }
    }

    private func makeBrainQuestion(
        _ text: String,
        for question: AskedQuestion,
        screen: ScreenPicture,
        context: QuestionContext,
        frontDocument: FrontWindowDocument?
    ) -> BrainQuestion {
        BrainQuestion(
            text: text,
            chatID: question.place.chatID,
            memoryText: memory.questionText(),
            screenJPEG: screen.jpegData,
            screenWidth: screen.width,
            screenHeight: screen.height,
            earlierExchanges: context.earlierExchanges,
            previousChatExchanges: context.previousChatExchanges,
            boardBrief: context.boardBrief,
            jobBrief: context.jobBrief,
            modelBrief: context.modelBrief,
            userMark: question.mark.flatMap { mark in
                UserMark(places: mark.picturePlaces(width: screen.width, height: screen.height))
            },
            givenFiles: context.files.map(\.file),
            filesExchange: context.filesExchange,
            windowStart: context.windowStart,
            frontDocument: frontDocument?.offer,
            asksForChatName: conversation.naming.needsName(question.place.chatID),
            chatNote: context.note,
            asksForNextSteps: conversation.nextStepSwitch.isOn
        )
    }

    // Counts and kinds only; the chat's id in Debug builds, where proofs follow a chat across launches.
    private func log(
        _ brainQuestion: BrainQuestion,
        context: QuestionContext,
        of question: AskedQuestion,
        offering frontDocument: FrontWindowDocument?
    ) {
        #if DEBUG
        logger.notice("The question's chat: \(question.place.chatID, privacy: .public)")
        #endif
        let exchanges = context.earlierExchanges.count
        logger.notice(
            """
            From its own chat the question gets \(exchanges, privacy: .public) earlier exchanges and \
            \(context.files.count, privacy: .public) files; it is told about a job: \
            \(!context.jobs.isEmpty, privacy: .public)
            """
        )
        let previous = context.previousChatExchanges.count
        logger.notice("From the previous chat the question gets \(previous, privacy: .public) exchanges")
        logger.notice("The question gets the note its chat started from: \(context.note != nil, privacy: .public)")
        let hasMark = brainQuestion.userMark != nil
        logger.notice("The question goes to the brain with the user's mark: \(hasMark, privacy: .public)")
        files.logSent(brainQuestion.givenFiles)
        let asksForName = brainQuestion.asksForChatName
        logger.notice("The question asks the brain to name its chat: \(asksForName, privacy: .public)")
        let asksForSteps = brainQuestion.asksForNextSteps
        logger.notice("The question asks the brain for next steps: \(asksForSteps, privacy: .public)")
        let offered = frontDocument?.kind ?? "none"
        logger.notice("The question offers the brain the front window's document: \(offered, privacy: .public)")
    }
}

private struct Asking {
    let question: AskedQuestion
    let voice: SpokenAnswer
    let pointing: Pointing?
    let memoryStamp: MemoryOffers.Stamp
}

private struct AnswerStart {
    let picture: ScreenPicture
    // Umi's own line about a file it cannot read, said before the brain's answer and kept in front of it. With no
    // text from the brain there is no answer to keep, so the line alone is never written as one.
    let line: String?
    // The files the question is asked with, so a job its answer starts can get a copy of those it names.
    let filesForJob: [JobUserFile]
    // The jobs of its chat the question was told about: the only ones its answer may stop or message.
    let jobsTold: [Job]
    // The 3D models still being built that the question was told about.
    let buildsTold: [ModelBuild]

    init(picture: ScreenPicture, line: String?, context: QuestionContext) {
        self.init(
            picture: picture, line: line, filesForJob: context.files.map(\.forJob), jobsTold: context.jobs,
            buildsTold: context.buildingModels
        )
    }

    init(
        picture: ScreenPicture,
        line: String?,
        filesForJob: [JobUserFile],
        jobsTold: [Job],
        buildsTold: [ModelBuild]
    ) {
        self.picture = picture
        self.line = line
        self.filesForJob = filesForJob
        self.jobsTold = jobsTold
        self.buildsTold = buildsTold
    }

    func shown(_ answer: String) -> String {
        guard let line, !answer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return answer }
        return line + " " + answer
    }

    func adding(_ newLine: String?) -> AnswerStart {
        guard let newLine else { return self }
        return AnswerStart(
            picture: picture, line: shown(newLine), filesForJob: filesForJob, jobsTold: jobsTold,
            buildsTold: buildsTold
        )
    }
}
