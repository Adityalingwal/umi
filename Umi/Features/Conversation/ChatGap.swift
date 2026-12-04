import Foundation
import OSLog

// The 30-minute rule. A spoken question goes to the chat current at key-down only while that chat was active within the
// gap: a question asked in it, a file given to it, a job's end line landing in it, or the user opening or starting it.
// After that it starts a new chat, which carries the previous chat's last exchanges from before it started; the chat
// keeps them (ChatShelf). The link to the chat before it holds for this run only.
struct ChatGap {
    static let usualLength: TimeInterval = 30 * 60
    private static let carriedCount = 3

    // The chat a new chat started after. Until its first kept exchange the new chat is only tried, and the chat before
    // it comes back if the user went nowhere else since (the navigation it was started at).
    private struct Link {
        let previousChat: UUID
        var triedAtNavigation: Int?
    }

    let length: TimeInterval
    private let logger: Logger
    private var activeAt: [UUID: Date] = [:]
    private var links: [UUID: Link] = [:]

    init(length: TimeInterval, logger: Logger) {
        self.length = length
        self.logger = logger
    }

    // Only a Debug build can shorten it, for proofs.
    static func length(defaults: UserDefaults) -> TimeInterval {
        #if DEBUG
        let seconds = defaults.double(forKey: "UmiNewChatAfter")
        if seconds > 0 {
            return seconds
        }
        #endif
        return usualLength
    }

    mutating func noteActivity(in chatID: UUID) {
        activeAt[chatID] = .now
    }

    // An empty chat, or one holding only the note it started from, takes the question whatever its age. The chat's
    // saved questions count too, so the chat current at launch is judged by its newest question.
    func startsNewChat(from chatID: UUID, messages: [ChatMessage], at time: Date) -> Bool {
        let asked = messages.filter { $0.author == .user }.map(\.time).max()
        guard messages.contains(where: { $0.note == nil }),
              let lastActive = [activeAt[chatID], asked].compactMap(\.self).max() else {
            return false
        }
        let idle = time.timeIntervalSince(lastActive)
        guard idle >= length else { return false }
        let (idleSeconds, gapSeconds) = (Int(idle), Int(length))
        logger.notice(
            """
            The chat was not active for \(idleSeconds, privacy: .public) s, more than the gap of \
            \(gapSeconds, privacy: .public) s: the spoken question starts a new chat once its words come
            """
        )
        return true
    }

    mutating func started(_ chatID: UUID, after previousChat: UUID, atNavigation navigation: Int) {
        links[chatID] = Link(previousChat: previousChat, triedAtNavigation: navigation)
        #if DEBUG
        logger.notice("The new chat \(chatID, privacy: .public) started after \(previousChat, privacy: .public)")
        #endif
        logger.notice("A spoken question after the gap started a new chat, which is current")
    }

    mutating func kept(_ chatID: UUID) {
        links[chatID]?.triedAtNavigation = nil
    }

    // The chat to make current again when a new chat's first question kept no exchange and nothing was opened since.
    // The new chat is forgotten; the chat before it is not made active by coming back.
    mutating func dropTried(_ chatID: UUID, atNavigation navigation: Int) -> UUID? {
        guard let link = links[chatID], link.triedAtNavigation == navigation else { return nil }
        links[chatID] = nil
        activeAt[chatID] = nil
        logger.notice("The new chat's first question kept no exchange, so the chat before it is current again")
        return link.previousChat
    }

    // The last exchanges of the chat before, as they stand when the new chat starts.
    static func carriedExchanges(from previousMessages: [ChatMessage]) -> [Exchange] {
        Array(Exchange.all(in: previousMessages).suffix(carriedCount))
    }

    // The chat a chat the 30-minute rule started came after.
    func chat(startedBefore chatID: UUID) -> UUID? {
        links[chatID]?.previousChat
    }

    // A chat the user asked to be a new chat while it held nothing yet gets nothing of the chat it started after.
    mutating func stopCarrying(into chatID: UUID) {
        links[chatID] = nil
    }

    mutating func clear() {
        activeAt.removeAll()
        links.removeAll()
    }
}
