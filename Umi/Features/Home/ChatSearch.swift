import Foundation
import Observation
import OSLog

// The search box of the chat window's left column and what it found. Each change of the text searches again; only the
// newest text's results are shown. The log holds counts and times, never the words or what they matched.
@Observable
final class ChatSearch {
    enum State: Equatable {
        // The box holds no word: the column lists the chats as usual.
        case off
        case found(ChatSearchResults)
        case failed
    }

    var text = "" {
        didSet { typedAt = .now }
    }
    // Kept until the results of the new text are in, so the column does not flicker between keystrokes.
    private(set) var state = State.off
    private(set) var isFieldWanted = false
    // While the box has the keyboard, Command+V pastes into it and never makes a waiting file.
    @ObservationIgnored private(set) var isFieldFocused = false
    @ObservationIgnored private var typedAt = ContinuousClock.now
    @ObservationIgnored private let conversation: Conversation
    @ObservationIgnored private let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Umi", category: "Home")

    init(conversation: Conversation) {
        self.conversation = conversation
    }

    // Called for each new text; a later text cancels an earlier search and is the only one shown.
    func findResults() async {
        let searched = text
        let started = typedAt
        guard let query = ChatSearchQuery(searched) else {
            state = .off
            return
        }
        do {
            guard let results = try await conversation.searching.search(query) else {
                logger.error("Search could not run: the chats store is not open")
                state = .failed
                return
            }
            guard !Task.isCancelled, searched == text else { return }
            state = .found(results)
            log(results, words: query.words.count, since: started)
        } catch is CancellationError {
            return
        } catch {
            guard searched == text else { return }
            logger.error("Search could not run: \(ChatStoreLog.code(of: error), privacy: .public)")
            state = .failed
        }
    }

    // Esc in the box, its "x", or Clear chat: the column lists the chats again.
    func clear() {
        text = ""
        state = .off
    }

    // Command+F.
    func wantField() {
        isFieldWanted = true
        logger.notice("Command+F asks for the search box")
    }

    func fieldFocusChanged(_ isFocused: Bool) {
        isFieldFocused = isFocused
    }

    func fieldTookFocus() {
        isFieldWanted = false
        logger.notice("The search box took the keyboard focus")
    }

    private func log(_ results: ChatSearchResults, words: Int, since typed: ContinuousClock.Instant) {
        let (found, shown) = (results.foundCount, results.shown.count)
        let store = results.storeTime / .milliseconds(1)
        let total = typed.duration(to: .now) / .milliseconds(1)
        logger.notice("Search: \(words, privacy: .public) words, \(found, privacy: .public) chats found")
        logger.notice("Search results shown: \(shown, privacy: .public)")
        logger.notice("Search time in the store: \(store, format: .fixed(precision: 1), privacy: .public) ms")
        logger.notice("Search time from the keystroke: \(total, format: .fixed(precision: 1), privacy: .public) ms")
    }
}
