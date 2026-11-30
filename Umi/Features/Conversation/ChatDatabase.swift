import Foundation
import GRDB

// The chats store's SQLite database: each change to the chat is written in one transaction.
nonisolated struct ChatDatabase: Sendable {
    struct SavedChat: Sendable {
        let id: UUID
        let messages: [ChatMessage]
    }

    struct Opened: Sendable {
        let database: ChatDatabase
        let chat: SavedChat?
        // What the old chat file held when this opening took it in; nil when an earlier opening did.
        let oldChat: OldChatFile.Reading?
    }

    private let queue: DatabaseQueue

    // Opening, the migrations and the first read are one step: SQLite may find a damaged page only when it reads.
    static func open(file: URL, oldChat: OldChatFile) throws -> Opened {
        do {
            let queue = try DatabaseQueue(path: file.path, configuration: configuration)
            let reading = try queue.read(ChatSchema.isOldChatTakenIn) ? nil : oldChat.read()
            try ChatSchema.migrator(oldChat: reading ?? .noFile).migrate(queue)
            return Opened(database: ChatDatabase(queue: queue), chat: try newestChat(in: queue), oldChat: reading)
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

    func write(_ messages: [ChatMessage], chat: UUID) async throws {
        do {
            try await queue.write { database in try ChatRows.replace(messages, ofChat: chat, in: database) }
        } catch let error as DatabaseError {
            throw ChatStoreError(error)
        }
    }

    func delete(chat: UUID) async throws {
        do {
            try await queue.write { database in try ChatRows.deleteChat(chat, in: database) }
        } catch let error as DatabaseError {
            throw ChatStoreError(error)
        }
    }

    private static func newestChat(in queue: DatabaseQueue) throws -> SavedChat? {
        try queue.read { database in
            try ChatRows.newestChat(in: database).map { SavedChat(id: $0.id, messages: $0.messages) }
        }
    }
}
