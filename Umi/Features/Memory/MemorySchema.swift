import GRDB

// The memory's table in Umi's local database file. The chats store's migrator runs this migration with its own, since
// the file is shared; deleting chats never touches this table.
nonisolated enum MemorySchema {
    static let migration = "memoryNotes"

    static func create(in database: Database) throws {
        try database.create(table: "memoryNote") { table in
            table.primaryKey("id", .integer)
            table.column("text", .text).notNull()
            table.column("kind", .text).notNull()
            table.column("savedAt", .datetime).notNull()
        }
    }
}
