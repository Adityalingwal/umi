import Foundation
import Observation
import OSLog

// Every chat of this run: the messages of each chat opened, the kept chats not opened yet, and the writing of them
// all to the chats store, one change after another.
@Observable
final class ChatShelf {
    private var opened: [UUID: [ChatMessage]] = [:]
    // The kept chats not opened yet in this run, as the store listed them.
    private var unopened: [UUID: ChatSummary] = [:]
    @ObservationIgnored private let store: ChatStore
    @ObservationIgnored private var database: ChatDatabase?
    @ObservationIgnored private var saving: Task<Void, Never>?
    @ObservationIgnored private let logger: Logger

    init(store: ChatStore, logger: Logger) {
        self.store = store
        self.logger = logger
    }

    // Newest activity first. Only kept chats are listed, and the current one once it holds a message; a chat whose
    // only question got no answer, or only a failure line, is not.
    func summaries(alsoListing currentChatID: UUID) -> [ChatSummary] {
        let listed = opened.filter { chatID, messages in
            chatID == currentChatID || messages.contains { $0.author == .umi && !$0.isFailureLine }
        }
        let opened = listed.compactMap { ChatSummary(id: $0.key, messages: $0.value) }
        return (opened + unopened.values).sorted {
            ($0.lastActivity, $0.id.uuidString) > ($1.lastActivity, $1.id.uuidString)
        }
    }

    // The chat current at quit, when it was kept.
    func load() async -> ChatDatabase.SavedChat? {
        let opening = await store.open()
        database = opening.database
        ChatStoreLog(logger: logger).opened(opening)
        unopened = Dictionary(opening.chats.map { ($0.id, $0) }) { first, _ in first }
        guard let current = opening.current else { return nil }
        unopened[current.id] = nil
        opened[current.id] = current.messages
        return current
    }

    func messages(of chatID: UUID) -> [ChatMessage]? {
        opened[chatID]
    }

    func start(_ chatID: UUID) {
        opened[chatID] = opened[chatID] ?? []
    }

    // An empty chat that was left is not listed and never was kept. True when it was put away.
    @discardableResult
    func putAwayIfEmpty(_ chatID: UUID) -> Bool {
        guard opened[chatID]?.isEmpty == true else { return false }
        opened[chatID] = nil
        return true
    }

    func change(_ chatID: UUID, _ change: (inout [ChatMessage]) -> Void) {
        guard opened[chatID] != nil else { return }
        change(&opened[chatID, default: []])
    }

    // True once the chat's messages are here; a kept chat is read from the store the first time.
    func read(_ chatID: UUID) async -> Bool {
        if opened[chatID] != nil { return true }
        guard unopened[chatID] != nil, let database else { return false }
        do {
            let messages = try await database.messages(ofChat: chatID)
            // Clear chat may have deleted it while it was read.
            guard unopened[chatID] != nil else { return opened[chatID] != nil }
            if opened[chatID] == nil {
                opened[chatID] = messages
            }
            unopened[chatID] = nil
            return true
        } catch {
            logger.error("A kept chat could not be read: \(ChatStoreLog.code(of: error), privacy: .public)")
            return false
        }
    }

    // Failure lines are for this run only; they are never written. A chat is kept only from its first line of Umi's
    // on, so a question that gets no answer leaves no chat. With no database, the chats live for this run.
    func save(_ chatID: UUID) {
        let kept = (opened[chatID] ?? []).filter { !$0.isFailureLine }
        let written = kept.contains { $0.author == .umi } ? kept : []
        guard let database else { return }
        afterEarlierSaves { [logger] in
            do {
                try await database.write(written, chat: chatID)
            } catch {
                logger.error("The chat could not be saved: \(ChatStoreLog.code(of: error), privacy: .public)")
            }
        }
    }

    // Recorded also while it is empty, so a chat kept after its first exchange is current at the next launch.
    func recordCurrent(_ chatID: UUID) {
        #if DEBUG
        logger.notice("The current chat: \(chatID, privacy: .public)")
        #endif
        guard let database else { return }
        afterEarlierSaves { [logger] in
            do {
                try await database.setCurrent(chat: chatID)
            } catch {
                logger.error("The current chat could not be saved: \(ChatStoreLog.code(of: error), privacy: .public)")
            }
        }
    }

    // Clear chat leaves no saved message on this Mac, and the new empty chat current.
    func deleteAll(makingCurrent chatID: UUID) {
        opened = [chatID: []]
        unopened.removeAll()
        afterEarlierSaves { [store, database, logger] in
            do {
                guard let database else {
                    try await store.removeLeftovers()
                    logger.error("The saved chats could not be deleted: the chats store is not open")
                    return
                }
                try await database.deleteAllChats(makingCurrent: chatID)
                try await store.removeLeftovers()
                logger.notice("Every saved chat was deleted, and no set-aside file is left")
            } catch {
                logger.error("The saved chats could not be deleted: \(ChatStoreLog.code(of: error), privacy: .public)")
            }
        }
    }

    // A file as a question takes it, with an id of its own. A pasted picture is written to its chat's folder then.
    func send(_ file: WaitingFile, inChat chatID: UUID) -> SentFile {
        let fileID = UUID()
        switch file.source {
        case .file(let place):
            return SentFile(id: fileID, name: file.name, place: place)
        case .pastedPicture(let picture):
            let keptPicture = keepPicture(picture, sentAs: fileID, inChat: chatID)
            return SentFile(id: fileID, name: file.name, place: nil, keptPicture: keptPicture)
        }
    }

    func followUpFiles(for question: QuestionPlace) -> [SentFile.Source] {
        FollowUpFiles.files(before: question.messageID, in: opened[question.chatID] ?? []).compactMap(source(of:))
    }

    // Written before the question that takes it is saved, and in the same line as every save, so Clear chat always
    // comes after it. Kept as it was pasted, a PNG or a TIFF.
    private func keepPicture(_ picture: Data, sentAs fileID: UUID, inChat chatID: UUID) -> String {
        let isPNG = picture.starts(with: [0x89, 0x50, 0x4E, 0x47])
        let path = ChatStore.keptPicturePath(of: fileID, inChat: chatID, fileExtension: isPNG ? "png" : "tiff")
        afterEarlierSaves { [store, logger] in
            do {
                try await store.keep(picture, at: path)
                #if DEBUG
                logger.notice("A pasted picture was kept in its chat's folder: \(path, privacy: .public)")
                #endif
                logger.notice("A pasted picture sent with a question was kept in its chat's folder")
            } catch {
                logger.error("A pasted picture could not be kept: \(ChatStoreLog.code(of: error), privacy: .public)")
            }
        }
        return path
    }

    // The pictures of a question that got no answer: they wait again in memory only.
    func removeKeptPictures(at paths: [String]) {
        guard !paths.isEmpty else { return }
        afterEarlierSaves { [store, logger] in
            do {
                try await store.removeKeptPictures(at: paths)
                let count = paths.count
                logger.notice("Kept pictures of a question with no answer were removed: \(count, privacy: .public)")
            } catch {
                logger.error("A kept picture could not be removed: \(ChatStoreLog.code(of: error), privacy: .public)")
            }
        }
    }

    // Nil for a picture pasted before pictures were kept.
    private func source(of file: SentFile) -> SentFile.Source? {
        if let place = file.place {
            return .file(place)
        }
        return file.keptPicture.map { .keptPicture(store.place(ofKeptPicture: $0)) }
    }

    func saved() async {
        await saving?.value
    }

    private func afterEarlierSaves(_ work: @escaping () async -> Void) {
        let previous = saving
        saving = Task {
            await previous?.value
            await work()
        }
    }
}
