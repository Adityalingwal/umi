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
    private var names = ChatNames()
    private var marks = ChatMarkBook()
    // Each deletion of one chat or of all counts, so what shows saved chats' words apart from the list can let them go.
    private(set) var deletionCount = 0
    @ObservationIgnored private let store: ChatStore
    @ObservationIgnored private(set) var database: ChatDatabase?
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
        let opened = listed.compactMap { chatID, messages in
            ChatSummary(
                id: chatID, messages: messages, givenName: names.name(of: chatID), marks: marks.marks(of: chatID)
            )
        }
        let unopened = unopened.values.map { $0.with(name: names.name(of: $0.id), marks: marks.marks(of: $0.id)) }
        return (opened + unopened).sorted {
            ($0.lastActivity, $0.id.uuidString) > ($1.lastActivity, $1.id.uuidString)
        }
    }

    // The chat current at quit, when it was kept.
    func load() async -> ChatDatabase.SavedChat? {
        let opening = await store.open()
        database = opening.database
        ChatStoreLog(logger: logger).opened(opening)
        unopened = Dictionary(opening.chats.map { ($0.id, $0) }) { first, _ in first }
        names = ChatNames(opening.chats)
        marks = ChatMarkBook(opening.chats, shownChat: marks.shownChat)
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
        names.forget(chatID)
        marks.forget(chatID)
        return true
    }

    func needsName(_ chatID: UUID) -> Bool {
        names.needsName(chatID)
    }

    func nameByBrain(_ chatID: UUID, _ name: String) -> Bool {
        guard opened[chatID] != nil, names.nameByBrain(chatID, name) else { return false }
        writeName(of: chatID)
        return true
    }

    func rename(_ chat: ChatSummary, to name: String) -> Bool {
        guard opened[chat.id] != nil || unopened[chat.id] != nil, names.rename(chat, to: name) else { return false }
        writeName(of: chat.id)
        return true
    }

    // Only the name is written, after the saves asked for before; a chat with no row yet gets it with its first save.
    private func writeName(of chatID: UUID) {
        let name = names.name(of: chatID)
        guard let database else { return }
        afterEarlierSaves { [logger] in
            do {
                try await database.setName(name, chat: chatID)
            } catch {
                logger.error("The chat's name could not be saved: \(ChatStoreLog.code(of: error), privacy: .public)")
            }
        }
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
        let (name, chatMarks) = (names.name(of: chatID), marks.marks(of: chatID))
        guard let database else { return }
        afterEarlierSaves { [logger] in
            do {
                try await database.write(written, name: name, marks: chatMarks, chat: chatID)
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
        names.removeAll()
        marks.removeAll()
        deletionCount += 1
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
            // With no database nothing is kept after this run, so the picture is not written.
            let keptPicture = database == nil ? nil : keepPicture(picture, sentAs: fileID, inChat: chatID)
            return SentFile(id: fileID, name: file.name, place: nil, keptPicture: keptPicture)
        }
    }

    // The files a new chat takes along from an earlier chat, each with an id of its own. A kept picture is copied into
    // the new chat's folder, in the line of saves and so before the new chat is first saved; with no database nothing
    // was kept, so a pasted picture has no file to take.
    func takeAlong(_ files: [SentFile], toChat chatID: UUID) -> [SentFile] {
        files.compactMap { file in
            let fileID = UUID()
            if let place = file.place {
                return SentFile(id: fileID, name: file.name, place: place)
            }
            guard let picture = file.keptPicture, database != nil else { return nil }
            let fileExtension = URL(filePath: picture).pathExtension
            let path = ChatStore.keptPicturePath(of: fileID, inChat: chatID, fileExtension: fileExtension)
            afterEarlierSaves { [store, logger] in
                do {
                    try await store.copyKeptPicture(from: picture, to: path)
                    logger.notice("A kept picture was taken along into the new chat's folder")
                } catch {
                    let code = ChatStoreLog.code(of: error)
                    logger.error("A kept picture could not be taken along: \(code, privacy: .public)")
                }
            }
            return SentFile(id: fileID, name: file.name, place: nil, keptPicture: path)
        }
    }

    // Not in the line of saves: a search never waits for the saves asked for, only for a write already running. Nil
    // when the store did not open, so no chat is kept to be found.
    func search(_ query: ChatSearchQuery) async throws -> ChatSearchResults? {
        guard let database else { return nil }
        return try await database.search(query)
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

// The chats' marks and the deleting of one chat, in their own extension so the class's body stays within SwiftLint's
// length limit.
extension ChatShelf {
    // A message added to the end of a chat, which may change the chat's marks.
    func add(_ message: ChatMessage, to chatID: UUID) {
        guard opened[chatID] != nil else { return }
        opened[chatID, default: []].append(message)
        landed(message, in: chatID)
    }

    // An answer lands once it is kept, after it was written as it came.
    func landed(_ message: ChatMessage, in chatID: UUID) {
        switch marks.land(message, in: chatID) {
        case .restored: marked(chatID, "A question in an archived chat brought it back")
        case .dotted: marked(chatID, "A chat the open window does not show got the dot")
        case nil: return
        }
    }

    func marks(of chatID: UUID) -> ChatMarks {
        marks.marks(of: chatID)
    }

    // True when the chat is kept or listed and its marks changed.
    @discardableResult
    func mark(_ chatID: UUID, _ change: (inout ChatMarkBook, UUID) -> Bool, logging event: StaticString) -> Bool {
        guard opened[chatID] != nil || unopened[chatID] != nil, change(&marks, chatID) else { return false }
        marked(chatID, event)
        return true
    }

    // The open window shows this chat, or none; showing it clears its dot.
    func show(_ chatID: UUID?) {
        guard let cleared = marks.show(chatID) else { return }
        marked(cleared, "The chat the open window shows lost its dot")
    }

    // Only the marks are written, after the saves asked for before; a chat with no row yet gets them with its first
    // save.
    private func marked(_ chatID: UUID, _ event: StaticString) {
        ChatStoreLog(logger: logger).marked(chatID, event)
        let chatMarks = marks.marks(of: chatID)
        guard let database else { return }
        afterEarlierSaves { [logger] in
            do {
                try await database.setMarks(chatMarks, chat: chatID)
            } catch {
                logger.error("The chat's marks could not be saved: \(ChatStoreLog.code(of: error), privacy: .public)")
            }
        }
    }

    // Its messages, notes and search entries go with its row, and its folder with every picture kept in it; a job
    // started from it keeps its own folder. Deleted after the saves asked for before, so none of them writes it again.
    func delete(_ chatID: UUID) {
        opened[chatID] = nil
        unopened[chatID] = nil
        names.forget(chatID)
        marks.forget(chatID)
        deletionCount += 1
        guard let database else { return }
        afterEarlierSaves { [store, logger] in
            do {
                try await database.delete(chat: chatID)
                let hadFolder = try await store.removeFolder(ofChat: chatID)
                ChatStoreLog(logger: logger).deleted(chatID, hadFolder: hadFolder)
            } catch {
                logger.error("The chat could not be deleted: \(ChatStoreLog.code(of: error), privacy: .public)")
            }
        }
    }

    // The drawing goes onto the answer of the chat's newest question, which is the answer that was drawn: nothing
    // else is asked in a chat while an answer runs, and a new question stops it first. The file is written in the line
    // of saves, before the save that points to it, so a delete or Clear chat always comes after it. False when the
    // answer is gone or already has a drawing, and with no database, since nothing is kept after this run.
    // A 3D model's page goes onto the answer to the question that asked for it (`asked`), which is not always the
    // chat's newest: the user may have asked more while it was built.
    func keepDrawing(
        _ file: Data,
        as drawing: ChatDrawing,
        underAnswerIn chatID: UUID,
        toQuestion asked: ChatMessage.ID? = nil
    ) -> Bool {
        guard database != nil, let messages = opened[chatID],
              let question = messages.lastIndex(where: { asked == nil ? $0.author == .user : $0.id == asked }),
              question + 1 < messages.endIndex,
              messages[question + 1].isAnswer, messages[question + 1].drawing == nil else { return false }
        opened[chatID]?[question + 1].drawing = drawing
        let path = ChatStore.drawingPath(of: drawing.id, inChat: chatID, isModel: drawing.isModel)
        afterEarlierSaves { [store, logger] in
            do {
                try await store.keep(file, at: path)
                logger.notice("A drawing was kept in its chat's folder")
            } catch {
                logger.error("A drawing could not be kept: \(ChatStoreLog.code(of: error), privacy: .public)")
            }
        }
        return true
    }

    // Nil when the file is gone or cannot be read.
    func drawingFile(_ drawingID: UUID, inChat chatID: UUID, isModel: Bool = false) async -> Data? {
        await saved()
        do {
            return try await store.read(at: ChatStore.drawingPath(of: drawingID, inChat: chatID, isModel: isModel))
        } catch {
            logger.error("A saved drawing could not be read: \(ChatStoreLog.code(of: error), privacy: .public)")
            return nil
        }
    }

    func hasDrawingFile(_ drawingID: UUID, inChat chatID: UUID, isModel: Bool = false) async -> Bool {
        await saved()
        return await store.fileExists(at: ChatStore.drawingPath(of: drawingID, inChat: chatID, isModel: isModel))
    }
}
