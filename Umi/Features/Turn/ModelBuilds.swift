import Foundation
import Observation
import OSLog

// The 3D models being built in the background, and the cards the chat shows for them. A build is not a job: it has no
// folder, is not listed under Jobs, and does not outlive this run. Each one asks its brain for the page on its own, so
// two builds, and an answer meanwhile, run side by side; only Umi's quiet moments decide when a finished one is shown.
@Observable
final class ModelBuilds {
    enum Ending {
        case ready(ModelBuild, ModelPage)
        case failed(ModelBuild)

        var build: ModelBuild {
            switch self {
            case .ready(let build, _), .failed(let build): build
            }
        }
    }

    // In the order they were asked; an ended card stays until a new build starts in its chat.
    private(set) var all: [ModelBuild] = []
    @ObservationIgnored let endings: AsyncStream<Ending>
    @ObservationIgnored private let endingContinuation: AsyncStream<Ending>.Continuation
    @ObservationIgnored private let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Umi", category: "Turn")
    @ObservationIgnored private var tasks: [UUID: Task<Void, Never>] = [:]
    // Builds that did not finish and whose failure line has not been said yet; their card stays until it is.
    // Set by whoever plays a ready model: called when a build is stopped, so a playback of it that has not started yet
    // is cancelled.
    @ObservationIgnored var onStopped: ((UUID) -> Void)?
    // Set at Quit: from then on no ending is said, even one already waiting.
    @ObservationIgnored private(set) var isQuitting = false
    @ObservationIgnored private var unsaidFailures: Set<UUID> = []

    init() {
        (endings, endingContinuation) = AsyncStream.makeStream(of: Ending.self)
    }

    // The builds still going in a chat, which the brain is told about.
    func building(inChat chatID: UUID) -> [ModelBuild] {
        all.filter { $0.chatID == chatID && $0.isBuilding }
    }

    func isBuilding(_ buildID: UUID) -> Bool {
        all.first { $0.id == buildID }?.isBuilding == true
    }

    func hasUnsaidFailure(_ buildID: UUID) -> Bool {
        unsaidFailures.contains(buildID)
    }

    func failureSaid(_ buildID: UUID) {
        unsaidFailures.remove(buildID)
    }

    func start(
        _ header: ModelHeader,
        picture: ScreenPicture,
        question: QuestionPlace,
        usesVoice: Bool,
        base: (() async -> ModelPage?)? = nil,
        make: @escaping (ModelRequest) -> AsyncThrowingStream<String, any Error>
    ) {
        all.removeAll { $0.chatID == question.chatID && !$0.isBuilding && !unsaidFailures.contains($0.id) }
        let build = ModelBuild(
            title: header.title,
            question: question,
            language: JobLanguage(task: header.title + (header.say ?? "")),
            usesVoice: usesVoice
        )
        all.append(build)
        let running = all.count { $0.isBuilding }
        logger.notice("A 3D model build started: \(build.id, privacy: .public), \(running, privacy: .public) building")
        tasks[build.id] = Task { [weak self] in
            await self?.run(build, header: header, picture: picture, base: base, answer: ModelAnswer(make: make))
        }
    }

    // The build ends at once and its card says it was stopped; no ready line is said and nothing is shown. False when
    // it was no longer building.
    @discardableResult
    func stop(_ buildID: UUID) -> Bool {
        guard end(buildID, as: .stopped) else { return false }
        tasks[buildID]?.cancel()
        tasks[buildID] = nil
        logger.notice("A 3D model build was stopped: \(buildID, privacy: .public)")
        onStopped?(buildID)
        return true
    }

    // Clearing or deleting a chat stops what was asked in it: no ready line, nothing shown, and no card.
    func remove(inChat chatID: UUID) {
        let removed = all.filter { $0.chatID == chatID }
        remove(removed)
    }

    func removeAll() {
        remove(all)
    }

    func stopAtQuit() {
        isQuitting = true
        unsaidFailures = []
        tasks.values.forEach { $0.cancel() }
        tasks = [:]
        endingContinuation.finish()
    }

    // The card's state moves on only from building, so a stop that came first is never undone by a finish.
    func markReady(_ buildID: UUID) -> Bool {
        end(buildID, as: .ready)
    }

    func markDidNotFinish(_ buildID: UUID) -> Bool {
        end(buildID, as: .didNotFinish)
    }

    private func run(
        _ build: ModelBuild,
        header: ModelHeader,
        picture: ScreenPicture,
        base: (() async -> ModelPage?)?,
        answer: ModelAnswer
    ) async {
        do {
            // A model that changes a kept one needs that page; with it gone the build does not start.
            var basePage: ModelPage?
            if let base {
                basePage = await base()
                try Task.checkCancellation()
                guard basePage != nil else { throw ModelError.failed }
            }
            let page = try await answer.page(for: header, picture: picture, base: basePage)
            guard !Task.isCancelled, isBuilding(build.id) else { return }
            tasks[build.id] = nil
            endingContinuation.yield(.ready(build, page))
        } catch is CancellationError {
            return
        } catch {
            guard !Task.isCancelled, markDidNotFinish(build.id) else { return }
            tasks[build.id] = nil
            logger.error("A 3D model build did not finish: \(build.id, privacy: .public)")
            unsaidFailures.insert(build.id)
            endingContinuation.yield(.failed(build))
        }
    }

    private func end(_ buildID: UUID, as state: ModelBuild.State) -> Bool {
        guard let index = all.firstIndex(where: { $0.id == buildID }), all[index].isBuilding else { return false }
        all[index].state = state
        return true
    }

    private func remove(_ builds: [ModelBuild]) {
        for build in builds {
            tasks[build.id]?.cancel()
            tasks[build.id] = nil
        }
        let ids = Set(builds.map(\.id))
        unsaidFailures.subtract(ids)
        all.removeAll { ids.contains($0.id) }
        logger.notice("3D model builds removed with their chat: \(builds.count, privacy: .public)")
    }
}
