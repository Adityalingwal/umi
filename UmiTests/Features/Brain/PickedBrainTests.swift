import Foundation
import Testing
@testable import Umi

struct PickedBrainTests {
    // The screen picture goes to the brain the question began with, even when Settings change while it is answered.
    @Test func aBrainSwitchWhileAQuestionIsAnsweredDoesNotMoveItsLaterCalls() throws {
        let folder = URL.temporaryDirectory.appending(path: "umi-picked-\(UUID().uuidString)")
        let suite = try #require(UserDefaults(suiteName: "umi-picked-\(UUID().uuidString)"))
        suite.set("claude", forKey: "brain")
        let chosen = ChosenBrain(
            claude: ClaudeBrain(
                subscription: ClaudeSubscription(
                    executable: ClaudeExecutable(fileManager: .default, onlyFolder: folder), environment: [:]
                ),
                api: nil
            ),
            codex: CodexSubscription(
                executable: CodexExecutable(fileManager: .default, onlyFolder: folder),
                folders: CodexFolders(bundleID: "umi-picked-test", environment: [:]),
                environment: [:]
            ),
            defaults: suite
        )
        let picked = chosen.picked()
        chosen.choose(.codex)
        #expect(chosen.choice == .codex)
        #expect((picked as? PickedBrain)?.kind == .claude)
        #expect((chosen.picked() as? PickedBrain)?.kind == .codex)
        chosen.stop()
    }
}
