import Foundation
import GRDB

// The chats store's SQLite database: each change to a chat is written in one transaction.
nonisolated struct ChatDatabase: Sendable {
    struct SavedChat: Sendable {
        let id: UUID
        let messages: [ChatMessage]
    }

    struct Opened: Sendable {
        let database: ChatDatabase
        let chats: [ChatSummary]
        // The chat that was current at quit, when it was kept.
        let current: SavedChat?
        // What the old chat file held when this opening took it in; nil when an earlier opening did.
        let oldChat: OldChatFile.Reading?
        let keptPictures: Set<String>
    }

    private let queue: DatabaseQueue

    // Opening, the migrations and the first read are one step: SQLite may find a damaged page only when it reads.
    static func open(file: URL, oldChat: OldChatFile) throws -> Opened {
        do {
            let queue = try DatabaseQueue(path: file.path, configuration: configuration)
            let reading = try queue.read(ChatSchema.isOldChatTakenIn) ? nil : oldChat.read()
            try ChatSchema.migrator(oldChat: reading ?? .noFile).migrate(queue)
            let (chats, current, pictures) = try queue.read { database in
                (
                    try ChatRows.summaries(in: database), try currentChat(in: database),
                    try ChatRows.keptPicturePaths(in: database)
                )
            }
            return Opened(
                database: ChatDatabase(queue: queue), chats: chats, current: current, oldChat: reading,
                keptPictures: pictures
            )
        } catch let error as DatabaseError {
            throw ChatStoreError(error)
        }
    }

    // A deleted chat's words, file names and addresses would otherwise stay readable in the file's freed pages.
    private static var configuration: Configuration {
        var configuration = Configuration()
        configuration.prepareDatabase { database in
            try database.execute(sql: "PRAGMA secure_delete = ON")
        }
        return configuration
    }

    // The chat's name goes in the same transaction; a chat with no message is not kept, and has no row to name.
    func write(_ messages: [ChatMessage], name: String?, chat: UUID) async throws {
        do {
            try await queue.write { database in
                try ChatRows.replace(messages, ofChat: chat, in: database)
                guard !messages.isEmpty else { return }
                try ChatRows.setName(name, ofChat: chat, in: database)
            }
        } catch let error as DatabaseError {
            throw ChatStoreError(error)
        }
    }

    func setName(_ name: String?, chat: UUID) async throws {
        do {
            try await queue.write { database in try ChatRows.setName(name, ofChat: chat, in: database) }
        } catch let error as DatabaseError {
            throw ChatStoreError(error)
        }
    }

    func messages(ofChat chat: UUID) async throws -> [ChatMessage] {
        do {
            return try await queue.read { database in try ChatRows.messages(ofChat: chat, in: database) }
        } catch let error as DatabaseError {
            throw ChatStoreError(error)
        }
    }

    func setCurrent(chat: UUID) async throws {
        do {
            try await queue.write { database in try ChatRows.setCurrentChat(chat, in: database) }
        } catch let error as DatabaseError {
            throw ChatStoreError(error)
        }
    }

    // Every chat goes in one transaction, and the new empty chat becomes the current one.
    func deleteAllChats(makingCurrent chat: UUID) async throws {
        do {
            try await queue.write { database in
                try ChatRows.deleteAllChats(in: database)
                try ChatRows.setCurrentChat(chat, in: database)
            }
        } catch let error as DatabaseError {
            throw ChatStoreError(error)
        }
    }

    private static func currentChat(in database: Database) throws -> SavedChat? {
        guard let id = try ChatRows.keptCurrentChatID(in: database) else { return nil }
        return SavedChat(id: id, messages: try ChatRows.messages(ofChat: id, in: database))
    }
}
