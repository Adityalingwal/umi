import AppKit
import OSLog

final class Turn {
    private let audioSource: any AudioSource
    private let speech: SpeechToText
    private let speaker: Speaker
    private let screen: ScreenCapture
    private let brain: BrainWithJobs
    private let builds: ModelBuilds
    private let conversation: Conversation
    private let memory: MemoryStore
    private let offers: MemoryOffers
    private let cursorStage: CursorStage
    private let pointer: Pointer
    private let board: Board
    private let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Umi", category: "Turn")
    private let parts: TurnParts
    private lazy var follower = VoiceFollower(board: board) { [cursorStage] in cursorStage.hide() }
    private let failureLines: FailureLines
    private let files = GivenFiles()
    private let frontWindow = FrontWindowReader()
    private lazy var modelEnds = ModelEndSpeech(
        builds: builds, speaker: speaker, parts: parts, board: board, conversation: conversation, follower: follower
    )
    private lazy var reading = BrainReading(
        brain: brain, builds: builds, conversation: conversation, memory: memory, offers: offers, board: board,
        follower: follower, files: files
    ) { [weak self] error, voice, question in
        self?.stop(because: error, voice: voice, showingUnder: question.failureShownUnder)
    }

    init(
        audioSource: any AudioSource,
        speech: SpeechToText,
        speaker: Speaker,
        screen: ScreenCapture,
        brain: BrainWithJobs,
        builds: ModelBuilds,
        conversation: Conversation,
        memory: MemoryStore,
        offers: MemoryOffers,
        cursor: UmiCursor,
        cursorPanel: CursorPanel,
        pointer: Pointer,
        board: Board,
        parts: TurnParts
    ) {
        self.audioSource = MeteredAudioSource(source: audioSource, cursor: cursor)
        self.speech = speech
        self.speaker = speaker
        self.screen = screen
        self.brain = brain
        self.builds = builds
        self.conversation = conversation
        self.memory = memory
        self.offers = offers
        failureLines = FailureLines(conversation: conversation)
        cursorStage = CursorStage(cursor: cursor, panel: cursorPanel)
        self.pointer = pointer
        self.board = board
        self.parts = parts
    }

    func handle(_ event: HoldEvent, inChat chatID: UUID, at time: Date) {
        switch event {
        case .began:
            begin(inChat: chatID, at: time)
        case .ended:
            end()
        case .cancelled:
            cancel()
            logger.notice("Hold cancelled by another key")
        }
    }

    var isAnswering: Bool {
        parts.speaking != nil || board.isDrawing
    }

    func escape() {
        offers.userMovedOn()
        parts.userActions += 1
        parts.escapes += 1
        guard isAnswering || parts.pointing?.isShowing == true || cursorStage.isFailed else { return }
        cancel()
        brain.brain.answerStoppedByUser()
        logger.notice("Esc: the question stopped")
    }

    func ask(typed text: String, readsAloud: Bool, inChat sentChat: UUID) {
        guard let chatID = conversation.chatForTypedQuestion(sentIn: sentChat) else { return }
        cancel()
        guard let underPointer = PointerScreen.current() else {
            logger.error("No screen is under the pointer")
            return
        }
        let (placed, taken) = conversation.addTypedQuestion(text, inChat: chatID, takingFiles: screen.isAllowed)
        parts.questionChat = placed.chatID
        let question = AskedQuestion(place: placed, way: .typed, mark: nil, files: taken, frontDocument: nil)
        logger.notice("A typed question came: \(text.count, privacy: .public) characters")
        let speaking = speaker.typedAnswer(readsAloud: readsAloud)
        parts.speaking = speaking
        start(speaking, for: question.way)
        guard screen.isAllowed else {
            stopWithoutScreen(voice: speaking, showingUnder: question.place)
            return
        }
        let (pointing, picture) = startLooking(at: underPointer)
        cursorStage.think()
        parts.answering = Task { [weak self] in
            await self?.answer(typed: text, question: question, picture: picture, voice: speaking, pointing: pointing)
        }
    }

    private func begin(inChat chatID: UUID, at keyDown: Date) {
        cancel()
        guard let underPointer = PointerScreen.current() else {
            logger.error("No screen is under the pointer")
            return
        }
        let hearing: HoldHearing
        let speaking: SpokenAnswer
        do {
            hearing = try speech.hearing(from: audioSource)
            speaking = try speaker.answer()
        } catch {
            fail(because: error)
            return
        }
        parts.speaking = speaking
        guard screen.isAllowed else {
            start(speaking, for: .spoken)
            stopWithoutScreen(voice: speaking, showingUnder: nil)
            return
        }
        startLooking(at: underPointer)
        parts.frontDocument = frontWindow.noteDocument(in: .shared, on: underPointer.screen)
        parts.trail = pointer.trail(on: underPointer.screen.frame, from: underPointer.pointer)
        conversation.spokenQuestionStarted(inChat: chatID, at: keyDown)
        cursorStage.listen()
        hearing.start()
        start(speaking, for: .spoken)
        parts.hearing = hearing
        logger.notice("Hold began")
    }

    private func end() {
        guard parts.answering == nil, let hearing = parts.hearing, let picture = parts.picture,
              let frontDocument = parts.frontDocument, let speaking = parts.speaking else { return }
        cursorStage.think()
        logger.notice("Hold ended")
        let mark = parts.trail?.end()
        logger.notice("The hold had a mark: \(mark != nil, privacy: .public)")
        let looked = Looked(picture: picture, frontDocument: frontDocument, mark: mark, pointing: parts.pointing)
        parts.answering = Task { [weak self] in
            await self?.answer(heardBy: hearing, looked: looked, voice: speaking)
        }
    }

    private func answer(heardBy hearing: HoldHearing, looked: Looked, voice: SpokenAnswer) async {
        let (picture, pointing) = (looked.picture, looked.pointing)
        defer {
            parts.release(voice)
            parts.release(picture)
            parts.release(looked.frontDocument)
            parts.release(hearing)
        }
        do {
            let heard = try await hearing.finish()
            guard !Task.isCancelled else { return }
            switch heard {
            case .words(let text):
                logger.notice("Heard \(text.count, privacy: .public) characters")
                let (place, waiting) = conversation.addSpokenQuestion(text)
                parts.questionChat = place.chatID
                let question = AskedQuestion(
                    place: place, way: .spoken, mark: looked.mark, files: waiting, frontDocument: looked.frontDocument
                )
                var asks = AnswerAsks()
                defer { reading.end(question, asks: asks) }
                asks = await reading.answer(text, to: question, picture: picture, voice: voice, pointing: pointing)
            case .silence:
                cursorStage.hide()
                pointing?.answerEnded()
                logger.notice("Silence: the question ended quietly, the brain not asked")
            case .soundWithoutWords:
                logger.notice("Sound without words: the brain not asked")
                voice.speak(UmiLine.couldNotHear)
                voice.endText()
                await follower.follow(voice, pointing: pointing)
            }
        } catch is CancellationError {
            return
        } catch {
            guard !Task.isCancelled else { return }
            stop(because: error, voice: voice, showingUnder: nil)
            await follower.follow(voice, pointing: pointing)
        }
    }

    private func answer(
        typed text: String,
        question: AskedQuestion,
        picture: Task<ScreenPicture, any Error>,
        voice: SpokenAnswer,
        pointing: Pointing?
    ) async {
        var asks = AnswerAsks()
        defer {
            parts.release(voice)
            parts.release(picture)
            reading.end(question, asks: asks)
        }
        asks = await reading.answer(text, to: question, picture: picture, voice: voice, pointing: pointing)
    }

    private func start(_ voice: SpokenAnswer, for way: ChatMessage.Way) {
        voice.start { [weak self] voice in
            self?.voiceFailed(voice, for: way)
        }
    }

    private func voiceFailed(_ voice: SpokenAnswer, for way: ChatMessage.Way) {
        guard parts.speaking === voice else { return }
        switch way {
        case .spoken:
            logger.error("The question failed: the voice could not speak")
            failAnswer()
        case .typed:
            logger.error("The voice could not speak: the typed answer goes on in the chat")
            cursorStage.hide()
        }
    }

    private func stop(because error: any Error, voice: SpokenAnswer, showingUnder typedQuestion: QuestionPlace?) {
        guard !failureLines.speak(for: error, by: voice, under: typedQuestion) else { return }
        fail(because: error)
    }

    @discardableResult
    private func startLooking(at underPointer: PointerScreen) -> (Pointing, Task<ScreenPicture, any Error>) {
        let pointing = pointer.pointing(
            on: underPointer.screen.frame,
            cursorRest: { [cursorStage] in cursorStage.restBesidePointer },
            onDepart: { [cursorStage] in cursorStage.hide() }
        )
        let picture = Task { [screen] in
            try await screen.picture(ofDisplay: underPointer.displayID)
        }
        parts.pointing = pointing
        parts.picture = picture
        return (pointing, picture)
    }
}

// In its own extension, so the class's body stays within SwiftLint's length limit.
extension Turn {
    fileprivate func fail(because error: any Error) {
        logger.error("The question failed with no line to speak: \(StopReason.text(for: error), privacy: .public)")
        failAnswer()
    }

    fileprivate func failAnswer() {
        cancel(byUser: false)
        cursorStage.fail()
    }

    // A user action that replaces the turn counts; a voice failure's own cancel does not.
    fileprivate func cancel(byUser: Bool = true) {
        if byUser {
            parts.userActions += 1
            offers.userMovedOn()
        }
        parts.stop()
        board.stop()
        cursorStage.hide()
    }

    fileprivate func stopWithoutScreen(voice: SpokenAnswer, showingUnder typedQuestion: QuestionPlace?) {
        parts.answering = Task { [weak self, screen] in
            let refusal = await screen.refusal()
            guard let self else { return }
            defer {
                parts.release(voice)
                if let typedQuestion {
                    conversation.endAnswer(to: typedQuestion)
                }
            }
            guard !Task.isCancelled else { return }
            stop(because: refusal, voice: voice, showingUnder: typedQuestion)
            await follower.followToEnd(voice, pointing: nil)
        }
    }

    // Clear chat also forgets the files of a question still being answered.
    func forgetFiles() {
        files.forget()
    }

    // A brain that keeps a conversation per chat lets go of the chat that is no longer in use.
    func chatInUseChanged(to chatID: UUID) {
        brain.brain.chatInUseChanged(to: chatID)
    }

    // A click on a "Drew …" line stops whatever is being answered, as a new hold does, and says the drawing again with
    // the voice, step by step. Nothing is asked of the brain and nothing is written into the chat.
    func replay(drawing drawingID: UUID, inChat chatID: UUID, readsAloud: Bool) async {
        parts.userActions += 1
        let askedAt = parts.userActions
        guard let kept = keptDrawing(drawingID, inChat: chatID),
              let file = await conversation.drawingFile(kept.id, inChat: chatID, isModel: kept.isModel) else {
            logger.error("A kept drawing could not be shown again: its file is missing")
            return
        }
        // The read took a moment: a delete, or a new question, since the click drops the click.
        guard askedAt == parts.userActions, keptDrawing(drawingID, inChat: chatID) != nil else {
            logger.notice("A click on a kept drawing was dropped: its chat or drawing changed while it was read")
            return
        }
        guard !kept.isModel else {
            replayModel(kept, file: file, inChat: chatID, readsAloud: readsAloud)
            return
        }
        guard let saved = SavedDrawing(id: kept.id, title: kept.title, svg: file) else {
            logger.error("A kept drawing could not be shown again: its file is not a drawing")
            return
        }
        cancel()
        let voice = speaker.typedAnswer(readsAloud: readsAloud)
        parts.speaking = voice
        parts.questionChat = chatID
        start(voice, for: .typed)
        board.replay(saved, forChat: chatID)
        DrawingPlayback(board: board, voice: voice).play(saved)
        voice.endText()
        board.endReading()
        let steps = saved.drawing.steps.count
        logger.notice("A kept drawing is shown again with the voice: \(steps, privacy: .public) steps")
        parts.answering = Task { [weak self] in
            guard let self else { return }
            await follower.followToEnd(voice, pointing: nil)
            parts.release(voice)
        }
    }

    // A kept 3D model runs again in the board's closed box and its steps are said with the voice, like a drawing's.
    private func replayModel(_ kept: ChatDrawing, file: Data, inChat chatID: UUID, readsAloud: Bool) {
        guard let page = String(data: file, encoding: .utf8).flatMap(ModelPage.init) else {
            logger.error("A kept 3D model could not be shown again: its file is not a page")
            return
        }
        cancel()
        let voice = speaker.typedAnswer(readsAloud: readsAloud)
        parts.speaking = voice
        parts.questionChat = chatID
        start(voice, for: .typed)
        parts.answering = Task { [weak self] in
            guard let self else { return }
            defer { parts.release(voice) }
            do {
                try await ModelPlayback(board: board, voice: voice).play(kept.title, page: page, forChat: chatID)
                board.showing(kept, keptIn: chatID)
                voice.endText()
                logger.notice("A kept 3D model is shown again with the voice")
            } catch is CancellationError {
                return
            } catch {
                logger.error("A kept 3D model could not be shown: \(StopReason.text(for: error), privacy: .public)")
                voice.speak(UmiLine.couldNotShowModel)
                voice.endText()
            }
            await follower.followToEnd(voice, pointing: nil)
        }
    }

    private func keptDrawing(_ drawingID: UUID, inChat chatID: UUID) -> ChatDrawing? {
        conversation.drawings(inChat: chatID).first { $0.id == drawingID }
    }

    // A 3D model that is ready, or a build that failed, is said once Umi is quiet; this runs for the whole run.
    func followModelEndings() async {
        await modelEnds.follow()
    }

    // Deleting a chat stops its answer exactly as Esc does; an answer in another chat goes on.
    func stopAnswer(inChat chatID: UUID) {
        guard parts.questionChat == chatID else { return }
        logger.notice("The chat being answered is deleted, so its answer stops")
        escape()
    }
}

// What a hold looked at when the talk key went down, kept for its answer.
private struct Looked {
    let picture: Task<ScreenPicture, any Error>
    let frontDocument: Task<FrontWindowDocument?, Never>
    let mark: PointerPath?
    let pointing: Pointing?
}
