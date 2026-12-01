import Foundation
import OSLog

// What the log says about the chats store: ids and counts, never a message's words, a file's name or an address.
struct ChatStoreLog {
    let logger: Logger

    func opened(_ opening: ChatStore.Opening) {
        place(opening.place)
        oldChat(opening.oldChat)
        leftPictures(opening.leftPictures)
        if let build = opening.searchIndexBuild {
            searchIndexBuilt(build)
        }
        logger.notice("Kept chats in the store: \(opening.chats.count, privacy: .public)")
        let named = opening.chats.count { $0.givenName != nil }
        logger.notice("Kept chats with a name: \(named, privacy: .public)")
        let pinned = opening.chats.count { $0.marks.isPinned }
        let archived = opening.chats.count { $0.marks.isArchived }
        let dotted = opening.chats.count { $0.marks.hasDot }
        logger.notice("Kept chats pinned \(pinned, privacy: .public), archived \(archived, privacy: .public)")
        logger.notice("Kept chats with the dot: \(dotted, privacy: .public)")
        guard let chat = opening.current else {
            logger.notice("No kept chat was current at quit, so an empty chat is current")
            return
        }
        let messages = chat.messages
        let files = messages.reduce(0) { $0 + $1.files.count }
        let sources = messages.reduce(0) { $0 + $1.sources.count }
        let madeFiles = messages.reduce(0) { $0 + ($1.madeFiles?.files.count ?? 0) }
        let count = messages.count
        logger.notice("The chat current at quit is current again: \(count, privacy: .public) messages")
        logger.notice("Sent files in the current chat: \(files, privacy: .public)")
        logger.notice("Sources in the current chat: \(sources, privacy: .public)")
        logger.notice("Job files in the current chat: \(madeFiles, privacy: .public)")
        // Ids only in Debug builds, where proofs compare them across launches.
        #if DEBUG
        for (index, summary) in opening.chats.enumerated() {
            logger.notice("Kept chat \(index + 1, privacy: .public): \(summary.id, privacy: .public)")
        }
        logger.notice("The current chat's id: \(chat.id, privacy: .public)")
        for (index, message) in messages.enumerated() {
            logger.notice("Saved message \(index + 1, privacy: .public): \(message.id, privacy: .public)")
        }
        #endif
    }

    // Counts only; the ids too in Debug builds, where proofs follow a chat across launches.
    func kept(_ question: QuestionPlace, answer: ChatMessage, messageCount: Int) {
        #if DEBUG
        logger.notice("Kept an exchange in chat \(question.chatID, privacy: .public)")
        logger.notice("Kept an exchange: question \(question.messageID, privacy: .public)")
        logger.notice("Kept an exchange: answer \(answer.id, privacy: .public)")
        #endif
        logger.notice("Kept an exchange: \(answer.text.count, privacy: .public) answer characters")
        logger.notice("The chat holds \(messageCount, privacy: .public) messages")
    }

    // Never the name itself.
    func named(_ chatID: UUID, isUsed: Bool) {
        guard isUsed else {
            logger.notice("The brain's name for the chat was not used: the chat has a name already, or is gone")
            return
        }
        logger.notice("The brain named the chat")
        #if DEBUG
        logger.notice("The brain named chat \(chatID, privacy: .public)")
        #endif
    }

    // Counts only, never the note's words or a file's name.
    func startedChat(
        _ chatID: UUID,
        from question: QuestionPlace,
        request: NewChatRequest,
        files: (taken: Int, unclear: Int),
        wentBack: Bool
    ) {
        let (hasNote, named) = (request.note != nil, request.fileNames.count)
        logger.notice("The answer asked for a new chat: a note \(hasNote, privacy: .public)")
        logger.notice("Files the note named: \(named, privacy: .public), taken along: \(files.taken, privacy: .public)")
        if files.unclear > 0 {
            logger.notice("File names two different files share, so none was taken: \(files.unclear, privacy: .public)")
        }
        if chatID != question.chatID {
            logger.notice("A new chat was started at the user's request and is current; the request stays in its chat")
        } else if wentBack {
            logger.notice("The 30-minute rule's chat is the new chat; the request went back to the chat before it")
        } else {
            logger.notice("The request's chat held nothing before it: no second chat, and the request is not kept")
        }
        #if DEBUG
        logger.notice("The new chat \(chatID, privacy: .public) started from chat \(question.chatID, privacy: .public)")
        #endif
    }

    func marked(_ chatID: UUID, _ event: StaticString) {
        logger.notice("\(event.description, privacy: .public)")
        #if DEBUG
        logger.notice("Its marks changed: chat \(chatID, privacy: .public)")
        #endif
    }

    // Counts only: what the chat's rows held, what is left of them, and whether it had a folder.
    func deleted(_ chatID: UUID, _ deletion: ChatDeletion, hadFolder: Bool) {
        let (messages, entries) = deletion.held
        logger.notice(
            "A chat was deleted: \(messages, privacy: .public) messages, \(entries, privacy: .public) search entries"
        )
        let (leftMessages, leftEntries) = deletion.left
        logger.notice(
            "Left of it: \(leftMessages, privacy: .public) messages, \(leftEntries, privacy: .public) search entries"
        )
        logger.notice("Its folder of kept pictures was removed: \(hadFolder, privacy: .public) (false: it had none)")
        #if DEBUG
        logger.notice("The deleted chat: \(chatID, privacy: .public)")
        #endif
    }

    func renamed(_ chatID: UUID) {
        logger.notice("The user renamed a chat")
        #if DEBUG
        logger.notice("The user renamed chat \(chatID, privacy: .public)")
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
            logger.notice("A new chats store was made; it starts with no chat")
        case .notOpened(let failure):
            logger.error("The chats store could not be opened: \(Self.code(of: failure), privacy: .public)")
            logger.notice("The chats store file was left as it is")
            logger.notice("The chats start empty and are kept for this run only")
        }
    }

    // Only at the launch whose opening built it.
    private func searchIndexBuilt(_ build: ChatDatabase.SearchIndexBuild) {
        let milliseconds = build.time / .milliseconds(1)
        logger.notice("The search index was built: \(build.entries, privacy: .public) entries")
        logger.notice("Building it took \(milliseconds, format: .fixed(precision: 1), privacy: .public) ms")
    }

    private func leftPictures(_ left: ChatStore.LeftPictures) {
        switch left {
        case .notLookedAt:
            logger.notice("Pictures no kept message points to were not looked for: the store did not open as it was")
        case .setAsideStoreBeside:
            logger.notice("Pictures no kept message points to were not looked for: a set-aside store is beside it")
        case .removed(let count):
            logger.notice("Pictures no kept message points to were removed: \(count, privacy: .public)")
        case .notRemoved(let error):
            let code = Self.code(of: error)
            logger.error("Pictures no kept message points to were not removed: \(code, privacy: .public)")
        }
    }

    private func oldChat(_ oldChat: ChatStore.OldChat) {
        switch oldChat {
        case .takenInBefore:
            logger.notice("The old chat file was taken in at an earlier launch; it is not read again")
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
