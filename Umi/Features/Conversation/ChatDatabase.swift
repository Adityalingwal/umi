import Foundation
import GRDB

// The chats store's SQLite database: each change to a chat is written in one transaction.
nonisolated struct ChatDatabase: Sendable {
    struct SavedChat: Sendable {
        let id: UUID
        let messages: [ChatMessage]
        let carried: [Exchange]
    }

    struct Opened: Sendable {
        let database: ChatDatabase
        let chats: [ChatSummary]
        // The chat that was current at quit, when it was kept.
        let current: SavedChat?
        // What the old chat file held when this opening took it in; nil when an earlier opening did.
        let oldChat: OldChatFile.Reading?
        // The pictures and the drawing files some kept message still points to.
        let keptPictures: Set<String>
        // Nil when an earlier opening built it.
        let searchIndexBuild: SearchIndexBuild?
    }

    struct SearchIndexBuild: Sendable {
        let entries: Int
        // The whole migration step of this opening, which on a kept store is only the index's.
        let time: Duration
    }

    private let queue: DatabaseQueue

    // The memory's table lives in this file too; the memory feature owns its schema and its queries.
    var memory: MemoryDatabase {
        MemoryDatabase(queue: queue)
    }

    // Opening, the migrations and the first read are one step: SQLite may find a damaged page only when it reads.
    static func open(file: URL, oldChat: OldChatFile) throws -> Opened {
        do {
            let queue = try DatabaseQueue(path: file.path, configuration: configuration)
            let reading = try queue.read(ChatSchema.isOldChatTakenIn) ? nil : oldChat.read()
            let buildsSearchIndex = try !queue.read(ChatSchema.isSearchIndexBuilt)
            let migrationStart = ContinuousClock.now
            try ChatSchema.migrator(oldChat: reading ?? .noFile).migrate(queue)
            let migrationTime = migrationStart.duration(to: .now)
            let (chats, current, pictures, entries) = try queue.read { database in
                (
                    try ChatRows.summaries(in: database), try currentChat(in: database),
                    try ChatRows.keptPicturePaths(in: database).union(ChatRows.keptDrawingPaths(in: database)),
                    buildsSearchIndex ? try ChatSearchIndex.entryCount(in: database) : 0
                )
            }
            return Opened(
                database: ChatDatabase(queue: queue), chats: chats, current: current, oldChat: reading,
                keptPictures: pictures,
                searchIndexBuild: buildsSearchIndex ? SearchIndexBuild(entries: entries, time: migrationTime) : nil
            )
        } catch let error as DatabaseError {
            throw ChatStoreError(error)
        }
    }

    // A deleted chat's words, file names and addresses would otherwise stay readable in the file's freed pages. The
    // search index's migration needs its text function on the connection.
    private static var configuration: Configuration {
        var configuration = Configuration()
        configuration.prepareDatabase { database in
            try database.execute(sql: "PRAGMA secure_delete = ON")
            database.add(function: ChatSearchIndex.searchableFunction)
        }
        return configuration
    }

    // The chat's name, marks and carried exchanges go in the same transaction; a chat with no message is not kept, and
    // has no row to name or to carry for.
    func write(
        _ messages: [ChatMessage],
        carried: [Exchange],
        name: String?,
        marks: ChatMarks,
        chat: UUID
    ) async throws {
        do {
            try await queue.write { database in
                try ChatRows.replace(messages, ofChat: chat, in: database)
                guard !messages.isEmpty else { return }
                try CarriedRows.replace(carried, ofChat: chat, in: database)
                try ChatRows.setName(name, ofChat: chat, in: database)
                try ChatRows.setMarks(marks, ofChat: chat, in: database)
                try ChatSearchIndex.update(chat: chat, in: database)
            }
        } catch let error as DatabaseError {
            throw ChatStoreError(error)
        }
    }

    func setName(_ name: String?, chat: UUID) async throws {
        do {
            try await queue.write { database in
                try ChatRows.setName(name, ofChat: chat, in: database)
                try ChatSearchIndex.update(chat: chat, in: database)
            }
        } catch let error as DatabaseError {
            throw ChatStoreError(error)
        }
    }

    func setMarks(_ marks: ChatMarks, chat: UUID) async throws {
        do {
            try await queue.write { database in try ChatRows.setMarks(marks, ofChat: chat, in: database) }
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

    func savedChat(_ chat: UUID) async throws -> SavedChat {
        do {
            return try await queue.read { database in try Self.savedChat(chat, in: database) }
        } catch let error as DatabaseError {
            throw ChatStoreError(error)
        }
    }

    // Read apart from the line of saves, though it waits for a write already running.
    func search(_ query: ChatSearchQuery) async throws -> ChatSearchResults {
        do {
            return try await queue.read { database in
                let start = ContinuousClock.now
                let (found, shown) = try ChatSearchRows.search(query, in: database)
                return ChatSearchResults(foundCount: found, shown: shown, storeTime: start.duration(to: .now))
            }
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
                try ChatSearchIndex.empty(in: database)
                try ChatRows.deleteAllChats(in: database)
                try ChatRows.setCurrentChat(chat, in: database)
            }
        } catch let error as DatabaseError {
            throw ChatStoreError(error)
        }
    }

    private static func currentChat(in database: Database) throws -> SavedChat? {
        guard let id = try ChatRows.keptCurrentChatID(in: database) else { return nil }
        return try savedChat(id, in: database)
    }

    private static func savedChat(_ id: UUID, in database: Database) throws -> SavedChat {
        SavedChat(
            id: id,
            messages: try ChatRows.messages(ofChat: id, in: database),
            carried: try CarriedRows.exchanges(ofChat: id, in: database)
        )
    }
}
