import Foundation
import GRDB

// The tables of the chats store, made and changed by migrations that each run once per database file.
nonisolated enum ChatSchema {
    private static let oldChatImport = "importOldChat"
    private static let searchIndex = "chatSearch"

    // The old chat is taken in by a migration, so it is written once, in the same transaction that records it.
    static func migrator(oldChat: OldChatFile.Reading) -> DatabaseMigrator {
        var migrator = DatabaseMigrator()
        migrator.registerMigration("createChats", migrate: createTables)
        migrator.registerMigration(oldChatImport) { database in
            guard case .messages(let messages) = oldChat else { return }
            try ChatRows.replace(messages, ofChat: UUID(), in: database)
        }
        migrator.registerMigration("currentChat", migrate: createCurrentChat)
        migrator.registerMigration("keptPictures", migrate: addKeptPictures)
        migrator.registerMigration("chatNames", migrate: addChatNames)
        migrator.registerMigration("chatNotes", migrate: createNotes)
        migrator.registerMigration(searchIndex, migrate: ChatSearchIndex.build)
        migrator.registerMigration("chatMarks", migrate: addChatMarks)
        migrator.registerMigration("chatDrawings", migrate: createDrawings)
        migrator.registerMigration("chatModels", migrate: addModelKind)
        migrator.registerMigration("chatMemoryLines", migrate: createMemoryLines)
        migrator.registerMigration("carriedExchanges", migrate: createCarriedExchanges)
        migrator.registerMigration(MemorySchema.migration, migrate: MemorySchema.create)
        migrator.registerMigration(MemorySchema.declinedMigration, migrate: MemorySchema.createDeclined)
        return migrator
    }

    static func isOldChatTakenIn(_ database: Database) throws -> Bool {
        try DatabaseMigrator().appliedIdentifiers(database).contains(oldChatImport)
    }

    static func isSearchIndexBuilt(_ database: Database) throws -> Bool {
        try DatabaseMigrator().appliedIdentifiers(database).contains(searchIndex)
    }

    private static func createTables(_ database: Database) throws {
        try database.create(table: "chat") { table in
            table.primaryKey("id", .text)
            table.column("created", .datetime).notNull()
        }
        try database.create(table: "message") { table in
            table.primaryKey("id", .text)
            table.column("chatID", .text).notNull().indexed().references("chat", onDelete: .cascade)
            table.column("position", .integer).notNull()
            table.column("author", .text).notNull()
            table.column("text", .text).notNull()
            table.column("time", .datetime).notNull()
            table.column("way", .text).notNull()
            // Set only on Umi's line about a job's end.
            table.column("jobID", .text)
        }
        try createAttachmentTable("sentFile", database: database) { table in
            table.column("name", .text).notNull()
            table.column("place", .text)
        }
        try createAttachmentTable("answerSource", database: database) { table in
            table.column("address", .text).notNull()
            table.column("siteName", .text).notNull()
        }
        try createAttachmentTable("madeFile", database: database) { table in
            table.column("name", .text).notNull()
        }
    }

    // A store from before many chats had one chat, which was the current one.
    private static func createCurrentChat(_ database: Database) throws {
        try database.create(table: "currentChat") { table in
            table.column("chatID", .text).notNull()
        }
        try database.execute(sql: "INSERT INTO currentChat (chatID) SELECT id FROM chat ORDER BY created DESC LIMIT 1")
    }

    // A pasted picture sent with a question is kept as a file in its chat's folder; the row holds only its path inside
    // the chats store's folder.
    private static func addKeptPictures(_ database: Database) throws {
        try database.alter(table: "sentFile") { table in
            table.add(column: "keptPicture", .text)
        }
    }

    // The name the brain or the user gave a chat; a chat with none is listed by the first words of its first question.
    private static func addChatNames(_ database: Database) throws {
        try database.alter(table: "chat") { table in
            table.add(column: "name", .text)
        }
    }

    // The note a chat started from, attached to that chat's first message, whose sent files are the files taken along.
    private static func createNotes(_ database: Database) throws {
        try createAttachmentTable("note", database: database) { table in
            table.column("text", .text).notNull()
        }
    }

    // What the left column shows beside a chat's name: the order it was pinned in, whether it is archived, and the dot.
    private static func addChatMarks(_ database: Database) throws {
        try database.alter(table: "chat") { table in
            table.add(column: "pinOrder", .integer)
            table.add(column: "isArchived", .boolean).notNull().defaults(to: false)
            table.add(column: "hasDot", .boolean).notNull().defaults(to: false)
        }
    }

    // The drawing an answer drew: its title here, its SVG as a file in the chat's folder named by this row's id.
    private static func createDrawings(_ database: Database) throws {
        try createAttachmentTable("drawing", database: database) { table in
            table.column("title", .text).notNull()
        }
    }

    // A 3D model is kept as a drawing is, with its page as the file; this tells the two apart.
    private static func addModelKind(_ database: Database) throws {
        try database.alter(table: "drawing") { table in
            table.add(column: "isModel", .boolean).notNull().defaults(to: false)
        }
    }

    // The lines under an answer that say what Umi did with its memory, kept with the answer.
    private static func createMemoryLines(_ database: Database) throws {
        try createAttachmentTable("memoryLine", database: database) { table in
            table.column("text", .text).notNull()
        }
    }

    // The last exchanges of the chat before, saved with a chat the 30-minute rule started; they are not messages.
    private static func createCarriedExchanges(_ database: Database) throws {
        try database.create(table: "carriedExchange") { table in
            table.column("chatID", .text).notNull().indexed().references("chat", onDelete: .cascade)
            table.column("position", .integer).notNull()
            table.column("question", .text).notNull()
            table.column("answer", .text).notNull()
            table.column("askedAt", .datetime).notNull()
        }
    }

    private static func createAttachmentTable(
        _ name: String,
        database: Database,
        columns: (TableDefinition) -> Void
    ) throws {
        try database.create(table: name) { table in
            table.primaryKey("id", .text)
            table.column("messageID", .text).notNull().indexed().references("message", onDelete: .cascade)
            table.column("position", .integer).notNull()
            columns(table)
        }
    }
}
