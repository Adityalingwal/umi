import GRDB

// The memory's tables in Umi's local database file. The chats store's migrator runs these migrations with its own,
// since the file is shared; deleting chats never touches these tables.
nonisolated enum MemorySchema {
    static let migration = "memoryNotes"
    static let declinedMigration = "memoryDeclinedOffers"

    static func create(in database: Database) throws {
        try database.create(table: "memoryNote") { table in
            table.primaryKey("id", .integer)
            table.column("text", .text).notNull()
            table.column("kind", .text).notNull()
            table.column("savedAt", .datetime).notNull()
        }
    }

    // Apart from the notes, so what the user did not keep never counts toward the size limit.
    static func createDeclined(in database: Database) throws {
        try database.create(table: "memoryDeclinedOffer") { table in
            table.primaryKey("id", .integer)
            table.column("text", .text).notNull()
            table.column("kind", .text).notNull()
            table.column("declinedAt", .datetime).notNull()
        }
    }
}
