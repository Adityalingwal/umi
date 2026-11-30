import Foundation
import OSLog

// What the log says about the chats store: ids and counts, never a message's words, a file's name or an address.
struct ChatStoreLog {
    let logger: Logger

    func opened(_ opening: ChatStore.Opening) {
        place(opening.place)
        oldChat(opening.oldChat)
        guard let chat = opening.chat else {
            logger.notice("There is no saved chat yet")
            return
        }
        let messages = chat.messages
        let files = messages.reduce(0) { $0 + $1.files.count }
        let sources = messages.reduce(0) { $0 + $1.sources.count }
        let madeFiles = messages.reduce(0) { $0 + ($1.madeFiles?.files.count ?? 0) }
        let count = messages.count
        logger.notice("The saved chat was read: \(count, privacy: .public) messages")
        logger.notice("Sent files in the saved chat: \(files, privacy: .public)")
        logger.notice("Sources in the saved chat: \(sources, privacy: .public)")
        logger.notice("Job files in the saved chat: \(madeFiles, privacy: .public)")
        // Ids only in Debug builds, where proofs compare them across launches.
        #if DEBUG
        logger.notice("The saved chat's id: \(chat.id, privacy: .public)")
        for (index, message) in messages.enumerated() {
            logger.notice("Saved message \(index + 1, privacy: .public): \(message.id, privacy: .public)")
        }
        #endif
    }

    // Only the error's domain and code: its description can hold a path or the file's text.
    nonisolated static func code(of error: any Error) -> String {
        let error = error as NSError
        return "\(error.domain) \(error.code)"
    }

    private func place(_ place: ChatStore.Place) {
        switch place {
        case .file:
            logger.notice("The chats store was opened: \(ChatStore.fileName, privacy: .public)")
        case .newFileAfterSettingAside(let damage):
            logger.error("The chats store is damaged: \(Self.code(of: damage), privacy: .public)")
            logger.notice("The damaged chats store was set aside as \(ChatStore.setAsideName, privacy: .public)")
            logger.notice("A new chats store was made; the chat starts empty")
        case .notOpened(let failure):
            logger.error("The chats store could not be opened: \(Self.code(of: failure), privacy: .public)")
            logger.notice("The chats store file was left as it is")
            logger.notice("The chat starts empty and is kept for this run only")
        }
    }

    private func oldChat(_ oldChat: ChatStore.OldChat) {
        switch oldChat {
        case .takenInBefore:
            logger.notice("The old chat file was taken in at an earlier launch; it is not read again")
        case .leftFromEarlier(let count, let isRemoved):
            logger.notice("An old chat file was left from an earlier import: \(count, privacy: .public) messages")
            if isRemoved {
                logger.notice("The old chat file left from the earlier import was removed, not read again")
            } else {
                logger.error("The old chat file left from the earlier import could not be removed")
            }
        case .noFile:
            logger.notice("There is no old chat file to take in")
        case .takenIn(let count, let isRemoved):
            logger.notice("The old chat file was taken in: \(count, privacy: .public) messages")
            if isRemoved {
                logger.notice("The old chat file was removed")
            } else {
                logger.error("The old chat file could not be removed; it is not read again")
            }
        case .unreadable:
            logger.error("The old chat file could not be read: it was left where it is, and no chat was made from it")
        case .notRead:
            logger.notice("The old chat file was not read")
        }
    }
}
