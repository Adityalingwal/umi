import Foundation

// The 3D model builds as one question's answer may use them: a build it starts belongs to the question's chat, and only
// a build of that chat can be stopped from it. The models the chat kept can be changed or shown again from it.
struct ChatModels {
    let builds: ModelBuilds
    let place: QuestionPlace
    // The builds the question was told about, which are the only ones its answer may stop.
    let told: [ModelBuild]
    let kept: KeptModels
    let make: (ModelRequest) -> AsyncThrowingStream<String, any Error>

    init(
        builds: ModelBuilds,
        place: QuestionPlace,
        told: [ModelBuild],
        conversation: Conversation,
        board: Board,
        make: @escaping (ModelRequest) -> AsyncThrowingStream<String, any Error>
    ) {
        self.builds = builds
        self.place = place
        self.told = told
        kept = KeptModels(chatID: place.chatID, conversation: conversation, board: board)
        self.make = make
    }

    private var chatID: UUID {
        place.chatID
    }

    // A model that changes a kept one is built from that page; a title that names no kept model starts nothing.
    func start(_ header: ModelHeader, picture: ScreenPicture, usesVoice: Bool) throws {
        var base: (() async -> ModelPage?)?
        if let title = header.base {
            guard let model = kept.named(title) else { throw ModelError.failed }
            base = { await kept.page(of: model) }
        }
        let calls = ModelCalls(base: base, make: make)
        builds.start(header, picture: picture, question: place, usesVoice: usesVoice, calls: calls)
    }

    // A kept model shown again by voice: its page runs in the board's closed box and its steps follow the voice.
    func show(_ model: ChatDrawing, board: Board, voice: SpokenAnswer) async throws {
        guard let page = await kept.page(of: model) else { throw ModelError.cannotShow }
        do {
            try await ModelPlayback(board: board, voice: voice).play(model.title, page: page, forChat: chatID)
            board.showing(model, keptIn: kept.source(of: model))
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            throw ModelError.cannotShow
        }
    }

    // Umi's line for the stop. A title names exactly one of the builds the question was told about, and that build
    // alone is stopped, only while it still builds. With no title, the build still going in the chat is meant, when
    // there is exactly one.
    func stop(_ ask: ModelStopAsk) -> String {
        let build: ModelBuild
        if let title = ask.title {
            let named = told.filter { $0.title.compare(title, options: .caseInsensitive) == .orderedSame }
            guard !named.isEmpty else { return "No 3D model with that title is being built." }
            guard named.count == 1, let only = named.first else { return Self.whichOne }
            build = only
        } else {
            let running = builds.building(inChat: chatID)
            guard !running.isEmpty else { return "No 3D model is being built, so there's nothing to stop." }
            guard running.count == 1, let only = running.first else { return Self.whichOne }
            build = only
        }
        guard builds.stop(build.id) else { return "That 3D model is no longer being built." }
        return ask.say ?? "I stopped the 3D model."
    }

    private static let whichOne = "More than one 3D model is being built. Tell me which one to stop."
}
