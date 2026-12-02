import OSLog

// A model that is ready, or a build that failed, is said only once Umi is quiet: no answer running or being said, and
// no hold. A ready model then opens the board on the chat that is current, says its ready line and plays its steps with
// the voice, as an answer does. It is played as an answer of the moment: Esc or a new hold stops it, and a build ends
// by being ready, so the next one waits for its own quiet moment.
final class ModelEndSpeech {
    private enum Outcome {
        case done
        // Stopped before its ready line was said, so it waits for the next quiet moment.
        case interrupted
    }

    private static let checkInterval = Duration.milliseconds(200)

    private let builds: ModelBuilds
    private let speaker: Speaker
    private let parts: TurnParts
    private let board: Board
    private let conversation: Conversation
    private let follower: VoiceFollower
    private let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Umi", category: "Turn")
    private var waiting: [ModelBuilds.Ending] = []
    private var saying: Task<Void, Never>?
    private var outcome = Outcome.done
    private var playingBuild: UUID?
    private var playing: Task<Void, Never>?

    init(
        builds: ModelBuilds,
        speaker: Speaker,
        parts: TurnParts,
        board: Board,
        conversation: Conversation,
        follower: VoiceFollower
    ) {
        self.builds = builds
        self.speaker = speaker
        self.parts = parts
        self.board = board
        self.conversation = conversation
        self.follower = follower
    }

    private var isTurnOver: Bool {
        parts.isQuiet(board: board)
    }

    func follow() async {
        builds.onStopped = { [weak self] id in self?.cancelPlayback(of: id) }
        for await ending in builds.endings {
            waiting.append(ending)
            if !isTurnOver {
                logger.notice("A 3D model build ended while a turn goes on: it waits until the turn is over")
            }
            guard saying == nil else { continue }
            saying = Task { [weak self] in
                await self?.sayWaiting()
            }
        }
        saying?.cancel()
        saying = nil
    }

    private func sayWaiting() async {
        defer { saying = nil }
        while let ending = waiting.first {
            guard isStillWanted(ending) else {
                waiting.removeFirst()
                continue
            }
            while !isTurnOver {
                try? await Task.sleep(for: Self.checkInterval)
                guard !Task.isCancelled else { return }
            }
            guard isStillWanted(ending) else { continue }
            if await say(ending) == .done {
                waiting.removeFirst()
            }
        }
    }

    // A build that was stopped, or whose chat was cleared or deleted, says nothing.
    private func isStillWanted(_ ending: ModelBuilds.Ending) -> Bool {
        guard !builds.isQuitting, !Task.isCancelled else { return false }
        switch ending {
        case .ready(let build, _): return builds.isBuilding(build.id)
        case .failed(let build): return builds.hasUnsaidFailure(build.id)
        }
    }

    // The voice is taken in the same step that found Umi quiet, so a job's line or another build never takes the same
    // moment.
    private func say(_ ending: ModelBuilds.Ending) async -> Outcome {
        let build = ending.build
        let chatID = conversation.currentChatID
        let voice = speaker.typedAnswer(readsAloud: build.usesVoice)
        parts.speaking = voice
        parts.questionChat = chatID
        voice.start { [logger] _ in
            logger.error("The voice failed while it said a 3D model's lines")
        }
        outcome = .done
        let escapes = parts.escapes
        let task = Task { [weak self] in
            guard let self else { return }
            outcome = await play(ending, with: voice, onChat: chatID)
        }
        parts.answering = task
        (playing, playingBuild) = (task, ending.build.id)
        await task.value
        (playing, playingBuild) = (nil, nil)
        parts.release(voice)
        guard outcome == .interrupted, parts.escapes != escapes else { return outcome }
        // Esc before the ready line is the user ending this model, not putting it off.
        builds.stop(ending.build.id)
        return .done
    }

    // The card's Stop, or the brain's, before the ready line started: the playback and the board it opened end now.
    private func cancelPlayback(of buildID: UUID) {
        guard playingBuild == buildID else { return }
        playing?.cancel()
        board.stop()
    }

    private func play(_ ending: ModelBuilds.Ending, with voice: SpokenAnswer, onChat chatID: UUID) async -> Outcome {
        switch ending {
        case .failed(let build):
            await sayFailure(of: build, with: voice)
            return .done
        case .ready(let build, let page):
            return await playReady(build, page: page, with: voice, onChat: chatID)
        }
    }

    // The model counts as shown, and its card says Done, only when its ready line starts to be said, or for a silent
    // one at its first step; stopped before that, it stays in line for the next quiet moment.
    private func playReady(
        _ build: ModelBuild,
        page: ModelPage,
        with voice: SpokenAnswer,
        onChat chatID: UUID
    ) async -> Outcome {
        do {
            let sentences = try await board.openModel(build.title, page: page.html, forChat: chatID)
            try Task.checkCancellation()
            guard conversation.currentChatID == chatID else {
                logger.notice("The chat changed while a 3D model loaded: it waits for the next quiet moment")
                board.stop()
                return .interrupted
            }
            guard builds.isBuilding(build.id) else {
                board.stop()
                return .done
            }
            voice.speak(ModelLine.ready(build))
            ModelPlayback(board: board, voice: voice).addSteps(sentences)
            voice.endText()
            var hasStarted = false
            await follower.followToEnd(voice, pointing: nil) { [builds, board, logger] in
                hasStarted = true
                guard builds.markReady(build.id) else {
                    board.stop()
                    voice.stop()
                    return
                }
                logger.notice("A 3D model is ready and shown: \(build.id, privacy: .public)")
                self.keep(build, page: page)
            }
            guard !hasStarted else { return .done }
            guard !Task.isCancelled else { return .interrupted }
            // The voice ended with no sound and no cancel: a retry would only fail again.
            logger.error("The voice ended before a 3D model's ready line started: the model ends")
            board.stop()
            _ = builds.markDidNotFinish(build.id)
            return .done
        } catch is CancellationError {
            logger.notice("The playing of a 3D model was stopped before its ready line")
            return builds.isBuilding(build.id) ? .interrupted : .done
        } catch {
            logger.error("A 3D model could not be shown: \(StopReason.text(for: error), privacy: .public)")
            if builds.markDidNotFinish(build.id) {
                await sayFailure(of: build, with: voice)
            }
            return .done
        }
    }

    // A model that was ready and began to play is kept with the answer that asked for it, in the chat it was asked in
    // even when another chat is open now; a page that breaks after its first step is kept whole.
    private func keep(_ build: ModelBuild, page: ModelPage) {
        let model = ChatDrawing(id: build.id, title: build.title, isModel: true)
        conversation.keepDrawing(
            Data(page.html.utf8), as: model, underAnswerIn: build.chatID, toQuestion: build.question.messageID
        )
        board.showing(model, keptIn: build.chatID)
    }

    private func sayFailure(of build: ModelBuild, with voice: SpokenAnswer) async {
        logger.notice("A 3D model's failure line is spoken: \(build.id, privacy: .public)")
        builds.failureSaid(build.id)
        voice.speak(ModelLine.failure(build))
        voice.endText()
        await follower.followToEnd(voice, pointing: nil)
    }
}
