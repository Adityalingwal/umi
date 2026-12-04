import Foundation
import OSLog

extension Conversation {
    // What the brain is given from the chat: its carried exchanges and its own finished ones, cut by the window's
    // rule. One log line per question, with numbers only.
    func window(ofChat chatID: UUID) -> BrainWindow {
        let window = BrainWindow(
            carried: shelf.carried(by: chatID), own: Exchange.all(in: shelf.messages(of: chatID) ?? [])
        )
        let (start, count, carried) = (window.start, window.count, window.carried.count)
        logger.notice(
            """
            The brain gets exchanges \(start, privacy: .public) to \(count, privacy: .public) of \
            \(count, privacy: .public), \(carried, privacy: .public) of them carried
            """
        )
        return window
    }
}
