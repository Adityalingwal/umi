import Foundation
import OSLog

final class ChosenBrain: Brain {
    private static let choiceKey = "brain"

    private let claude: ClaudeBrain
    private let codex: CodexSubscription
    private let defaults: UserDefaults
    private let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Umi", category: "Brain")
    private(set) var choice: BrainKind

    init(claude: ClaudeBrain, codex: CodexSubscription, defaults: UserDefaults) {
        self.claude = claude
        self.codex = codex
        self.defaults = defaults
        choice = defaults.string(forKey: Self.choiceKey).flatMap(BrainKind.init(rawValue:)) ?? .claude
    }

    func prepare() {
        logger.notice("The chosen brain is \(self.choice.title, privacy: .public)")
        prepare(choice)
    }

    func choose(_ brain: BrainKind) {
        guard brain != choice else { return }
        let outgoing = choice
        choice = brain
        defaults.set(brain.rawValue, forKey: Self.choiceKey)
        logger.notice("The brain is now \(brain.title, privacy: .public)")
        switch outgoing {
        case .claude: claude.brainSwitched()
        case .codex: codex.brainSwitched()
        }
        prepare(brain)
    }

    func stop() {
        claude.stop()
        codex.stop()
    }

    func chatInUseChanged(to chatID: UUID) {
        claude.chatInUseChanged(to: chatID)
        codex.chatInUseChanged(to: chatID)
    }

    func answerStoppedByUser() {
        claude.answerStoppedByUser()
        codex.answerStoppedByUser()
    }

    func answer(_ question: BrainQuestion) -> AsyncThrowingStream<String, any Error> {
        picked().answer(question)
    }

    func makeModel(_ request: ModelRequest) -> AsyncThrowingStream<String, any Error> {
        picked().makeModel(request)
    }

    func picked() -> any Brain {
        PickedBrain(kind: choice, claude: claude, codex: codex)
    }

    private func prepare(_ brain: BrainKind) {
        switch brain {
        case .claude: claude.prepareIfNeeded()
        case .codex: codex.prepare()
        }
    }
}
