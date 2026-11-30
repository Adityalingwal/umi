import Foundation

// Where the chats are kept on this Mac: one SQLite file in Umi's folder. The old chat file is taken in once, and a
// file SQLite finds damaged is set aside under one name, so a newer one replaces an older one.
nonisolated struct ChatStore: Sendable {
    enum Place: Sendable {
        case file
        case newFileAfterSettingAside(any Error)
        // Not opened, and the file left as it is (it may be busy): the chat is kept for this run only.
        case notOpened(any Error)
    }

    enum OldChat: Sendable {
        case takenInBefore
        case noFile
        case takenIn(messages: Int, isRemoved: Bool)
        case leftFromEarlier(messages: Int, isRemoved: Bool)
        case unreadable
        case notRead
    }

    struct Opening: Sendable {
        let database: ChatDatabase?
        let chat: ChatDatabase.SavedChat?
        let place: Place
        let oldChat: OldChat
    }

    static let fileName = "chats.sqlite"
    static let setAsideName = "chats-unreadable.sqlite"
    private static let fileSuffixes = ["", "-journal", "-wal", "-shm"]

    private let folder: URL
    private var file: URL { folder.appending(path: Self.fileName) }
    private var oldChatFile: OldChatFile { OldChatFile(folder: folder) }

    init(folder: URL) {
        self.folder = folder
    }

    @concurrent
    func open() async -> Opening {
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            return opening(try ChatDatabase.open(file: file, oldChat: oldChatFile), place: .file)
        } catch let error as ChatStoreError where error.isDamagedFile {
            return openAfterSettingAside(damage: error)
        } catch {
            return notOpened(failure: error)
        }
    }

    // Clear chat leaves no saved message on this Mac: also no set-aside database, no chat file an older build set
    // aside, and no old chat file left because it could not be read.
    @concurrent
    func removeLeftovers() async throws {
        let fileManager = FileManager.default
        let names = Self.fileSuffixes.map { Self.setAsideName + $0 } + [OldChatFile.setAsideName, OldChatFile.name]
        for name in names {
            let leftover = folder.appending(path: name)
            guard fileManager.fileExists(atPath: leftover.path) else { continue }
            try fileManager.removeItem(at: leftover)
        }
    }

    private func openAfterSettingAside(damage: ChatStoreError) -> Opening {
        do {
            try setAside()
            let opened = try ChatDatabase.open(file: file, oldChat: oldChatFile)
            return opening(opened, place: .newFileAfterSettingAside(damage))
        } catch {
            return notOpened(failure: error)
        }
    }

    private func notOpened(failure: any Error) -> Opening {
        Opening(database: nil, chat: nil, place: .notOpened(failure), oldChat: .notRead)
    }

    private func opening(_ opened: ChatDatabase.Opened, place: Place) -> Opening {
        Opening(database: opened.database, chat: opened.chat, place: place, oldChat: finishTakingIn(opened.oldChat))
    }

    // The old file goes only once the database holds what it read; an unreadable one is left where it is.
    private func finishTakingIn(_ reading: OldChatFile.Reading?) -> OldChat {
        switch reading {
        case nil: return removingLeftover()
        case .noFile: return .noFile
        case .unreadable: return .unreadable
        case .messages(let messages):
            do {
                try FileManager.default.removeItem(at: oldChatFile.file)
                return .takenIn(messages: messages.count, isRemoved: true)
            } catch {
                return .takenIn(messages: messages.count, isRemoved: false)
            }
        }
    }

    // An old file still there after an earlier opening took it in (Umi stopped, or the removal failed) goes now;
    // one that cannot be read was left on purpose and stays.
    private func removingLeftover() -> OldChat {
        guard case .messages(let messages) = oldChatFile.read() else { return .takenInBefore }
        do {
            try FileManager.default.removeItem(at: oldChatFile.file)
            return .leftFromEarlier(messages: messages.count, isRemoved: true)
        } catch {
            return .leftFromEarlier(messages: messages.count, isRemoved: false)
        }
    }

    private func setAside() throws {
        let fileManager = FileManager.default
        for suffix in Self.fileSuffixes {
            let damaged = folder.appending(path: Self.fileName + suffix)
            let setAside = folder.appending(path: Self.setAsideName + suffix)
            if fileManager.fileExists(atPath: setAside.path) {
                try fileManager.removeItem(at: setAside)
            }
            guard fileManager.fileExists(atPath: damaged.path) else { continue }
            try fileManager.moveItem(at: damaged, to: setAside)
        }
    }
}
