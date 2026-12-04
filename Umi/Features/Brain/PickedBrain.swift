import Foundation
import OSLog

// The chosen brain at the moment a question began, fixed for all its calls.
struct PickedBrain: Brain {
    let kind: BrainKind
    let claude: ClaudeBrain
    let codex: CodexSubscription
    private let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Umi", category: "Brain")

    init(kind: BrainKind, claude: ClaudeBrain, codex: CodexSubscription) {
        self.kind = kind
        self.claude = claude
        self.codex = codex
    }

    func answer(_ question: BrainQuestion) -> AsyncThrowingStream<String, any Error> {
        logger.notice("Asking \(kind.title, privacy: .public)")
        switch kind {
        case .claude: return claude.answer(question)
        case .codex: return CodexWithClaudeBehind(codex: codex, claude: claude).answer(question)
        }
    }

    func makeModel(_ request: ModelRequest) -> AsyncThrowingStream<String, any Error> {
        logger.notice("Asking \(kind.title, privacy: .public) for a 3D model")
        switch kind {
        case .claude: return claude.makeModel(request)
        case .codex: return CodexWithClaudeBehind(codex: codex, claude: claude).makeModel(request)
        }
    }
}
