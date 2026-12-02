import Foundation

// Where the chats are kept on this Mac: one SQLite file in Umi's folder. The old chat file is taken in once, and a
// file SQLite finds damaged is set aside under one name, so a newer one replaces an older one.
nonisolated struct ChatStore: Sendable {
    enum Place: Sendable {
        case file
        case newFileAfterSettingAside(any Error)
        // Not opened, and the file left as it is (it may be busy): the chats are kept for this run only.
        case notOpened(any Error)

        var isFile: Bool {
            if case .file = self { true } else { false }
        }
    }

    enum OldChat: Sendable {
        case takenInBefore
        case noFile
        case takenIn(messages: Int, isRemoved: Bool)
        case unreadable
        case notRead
    }

    enum LeftPictures: Sendable {
        // After a store was set aside, or when it did not open, no row can be trusted to tell which pictures are kept.
        case notLookedAt
        // A set-aside database beside the store may still point to pictures.
        case setAsideStoreBeside
        case removed(Int)
        case notRemoved(any Error)
    }

    struct Opening: Sendable {
        let database: ChatDatabase?
        let chats: [ChatSummary]
        let current: ChatDatabase.SavedChat?
        let place: Place
        let oldChat: OldChat
        let leftPictures: LeftPictures
        let searchIndexBuild: ChatDatabase.SearchIndexBuild?
    }

    static let fileName = "chats.sqlite"
    static let setAsideName = "chats-unreadable.sqlite"
    // One folder per chat inside it, for the pasted pictures sent in that chat.
    private static let chatFoldersName = "Chats"
    private static let drawingExtension = "svg"
    private static let modelExtension = "html"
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

    // The path a pasted picture sent in a chat is kept under, inside this folder; the database holds only this.
    static func keptPicturePath(of fileID: UUID, inChat chatID: UUID, fileExtension: String) -> String {
        "\(chatFoldersName)/\(chatID.uuidString)/\(fileID.uuidString).\(fileExtension)"
    }

    // A drawing's SVG, or a 3D model's page, is kept in the same chat folder, so the chat's going takes it too.
    static func drawingPath(of drawingID: UUID, inChat chatID: UUID, isModel: Bool = false) -> String {
        keptPicturePath(of: drawingID, inChat: chatID, fileExtension: isModel ? modelExtension : drawingExtension)
    }

    func place(ofKeptPicture path: String) -> URL {
        folder.appending(path: path)
    }

    @concurrent
    func keep(_ picture: Data, at path: String) async throws {
        let place = self.place(ofKeptPicture: path)
        let chatFolder = place.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: chatFolder, withIntermediateDirectories: true)
        try picture.write(to: place, options: .atomic)
    }

    @concurrent
    func read(at path: String) async throws -> Data {
        try Data(contentsOf: place(ofKeptPicture: path))
    }

    @concurrent
    func fileExists(at path: String) async -> Bool {
        FileManager.default.fileExists(atPath: place(ofKeptPicture: path).path)
    }

    // A pasted picture taken along to a new chat is copied into that chat's own folder, so the earlier chat's going
    // never takes it away.
    @concurrent
    func copyKeptPicture(from path: String, to newPath: String) async throws {
        let fileManager = FileManager.default
        let place = self.place(ofKeptPicture: newPath)
        try fileManager.createDirectory(at: place.deletingLastPathComponent(), withIntermediateDirectories: true)
        try fileManager.copyItem(at: self.place(ofKeptPicture: path), to: place)
    }

    // A chat's folder goes when its last picture goes.
    @concurrent
    func removeKeptPictures(at paths: [String]) async throws {
        let fileManager = FileManager.default
        for path in paths {
            let place = self.place(ofKeptPicture: path)
            if fileManager.fileExists(atPath: place.path) {
                try fileManager.removeItem(at: place)
            }
            let chatFolder = place.deletingLastPathComponent()
            if fileManager.fileExists(atPath: chatFolder.path),
               try fileManager.contentsOfDirectory(atPath: chatFolder.path).isEmpty {
                try fileManager.removeItem(at: chatFolder)
            }
        }
    }

    // A deleted chat's folder goes whole, with every picture kept in it. True when there was one.
    @concurrent
    func removeFolder(ofChat chatID: UUID) async throws -> Bool {
        let chatFolder = folder.appending(path: Self.chatFoldersName).appending(path: chatID.uuidString)
        guard FileManager.default.fileExists(atPath: chatFolder.path) else { return false }
        try FileManager.default.removeItem(at: chatFolder)
        return true
    }

    // Clear chat leaves no saved message on this Mac: also no chat's folder with its kept pictures, no set-aside
    // database, no chat file an older build set aside, and no old chat file left beside the database (unreadable, or
    // not removed after its import).
    @concurrent
    func removeLeftovers() async throws {
        let fileManager = FileManager.default
        let names = Self.fileSuffixes.map { Self.setAsideName + $0 } + [OldChatFile.setAsideName, OldChatFile.name]
            + [Self.chatFoldersName]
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
        Opening(
            database: nil, chats: [], current: nil, place: .notOpened(failure), oldChat: .notRead,
            leftPictures: .notLookedAt, searchIndexBuild: nil
        )
    }

    private func opening(_ opened: ChatDatabase.Opened, place: Place) -> Opening {
        Opening(
            database: opened.database,
            chats: opened.chats,
            current: opened.current,
            place: place,
            oldChat: finishTakingIn(opened.oldChat),
            leftPictures: place.isFile ? removeLeftPictures(keeping: opened.keptPictures) : .notLookedAt,
            searchIndexBuild: opened.searchIndexBuild
        )
    }

    // A picture or a drawing is written before the save that points to it; if Umi stopped before that save, no row
    // points to it. Such files, and the chat folders they leave empty, go at the next plain opening. Only the
    // picture and drawing files Umi writes are looked at, never a folder or anything else; and not while a set-aside
    // database is beside the store, since its rows may still point to them.
    private func removeLeftPictures(keeping kept: Set<String>) -> LeftPictures {
        let fileManager = FileManager.default
        let chats = folder.appending(path: Self.chatFoldersName)
        guard !fileManager.fileExists(atPath: folder.appending(path: Self.setAsideName).path) else {
            return .setAsideStoreBeside
        }
        guard fileManager.fileExists(atPath: chats.path) else { return .removed(0) }
        do {
            var removed = 0
            for chatFolder in try entries(of: chats) where try isFolder(chatFolder) {
                let chat = chatFolder.lastPathComponent
                for picture in try entries(of: chatFolder) where try isWrittenFile(picture)
                    && !kept.contains("\(Self.chatFoldersName)/\(chat)/\(picture.lastPathComponent)") {
                    try fileManager.removeItem(at: picture)
                    removed += 1
                }
                if try entries(of: chatFolder).isEmpty {
                    try fileManager.removeItem(at: chatFolder)
                }
            }
            return .removed(removed)
        } catch {
            return .notRemoved(error)
        }
    }

    private func entries(of folder: URL) throws -> [URL] {
        try FileManager.default.contentsOfDirectory(
            at: folder, includingPropertiesForKeys: [.isRegularFileKey, .isDirectoryKey]
        )
    }

    private func isFolder(_ entry: URL) throws -> Bool {
        try entry.resourceValues(forKeys: [.isDirectoryKey]).isDirectory == true
    }

    private func isWrittenFile(_ entry: URL) throws -> Bool {
        try entry.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true
            && ["png", "tiff", Self.drawingExtension, Self.modelExtension].contains(entry.pathExtension)
    }

    // The old file goes only once the database holds what it read; an unreadable one is left where it is.
    private func finishTakingIn(_ reading: OldChatFile.Reading?) -> OldChat {
        switch reading {
        case nil: return .takenInBefore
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
