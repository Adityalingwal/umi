import Foundation
import OSLog

extension Conversation {
    // What the brain is given from the question's chat: its carried exchanges and its own finished ones, cut by the
    // window's rule, with the place of the newest set of given files, and where that set is read again from. All of it
    // comes from one read of the chat's messages. One log line per question, with numbers only.
    func window(for question: QuestionPlace) -> (window: BrainWindow, followUpFiles: [SentFile.Source]) {
        let messages = shelf.messages(of: question.chatID) ?? []
        let filesMessage = FollowUpFiles.message(before: question.messageID, in: messages)
        let window = BrainWindow(
            carried: shelf.carried(by: question.chatID),
            own: Exchange.all(in: messages),
            filesCameWith: filesMessage.flatMap { Exchange.position(ofQuestion: $0.id, in: messages) }
        )
        let (start, count, carried) = (window.start, window.count, window.carried.count)
        logger.notice(
            """
            The brain gets exchanges \(start, privacy: .public) to \(count, privacy: .public) of \
            \(count, privacy: .public), \(carried, privacy: .public) of them carried
            """
        )
        return (window, (filesMessage?.files ?? []).compactMap(shelf.source(of:)))
    }
}
