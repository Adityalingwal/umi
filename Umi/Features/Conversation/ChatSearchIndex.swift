import Foundation
import GRDB

// The full-text index of chat names and messages (a note stands for its message's text). Each entry's rowid is its
// chat's search key shifted left 32 bits, plus 0 for the name or the message's position plus 1, so a hit names its chat
// without reading the entry's text.
nonisolated enum ChatSearchIndex {
    private static let lowBits: Int64 = 0xFFFF_FFFF

    // The one form of text the index holds and a query looks for: NFC, so one letter typed two ways (a Devanagari
    // nukta letter such as U+0958, or U+0915 with U+093C) is one word.
    static func searchable(_ text: String) -> String {
        text.precomposedStringWithCanonicalMapping
    }

    // The same, for the migration's SQL; registered on every connection.
    static let searchableFunction = DatabaseFunction("umiSearchable", argumentCount: 1, pure: true) { values in
        String.fromDatabaseValue(values[0]).map(searchable)
    }

    static func searchKey(ofEntry rowID: Int64) -> Int64 {
        rowID >> 32
    }

    static func nameEntry(ofChat searchKey: Int64) -> Int64 {
        searchKey << 32
    }

    // The position of a message's entry; nil for the name's.
    static func position(ofEntry rowID: Int64) -> Int? {
        let low = rowID & lowBits
        return low == 0 ? nil : Int(low - 1)
    }

    // unicode61 alone splits a Devanagari word at every matra and drops it; with the mark categories each word stays
    // whole. remove_diacritics 2 folds case and accents, so Roman Hindi "dekhā" matches "dekha". The prefix indexes
    // keep a one- or two-letter last word fast while typing.
    static func create(in database: Database) throws {
        try database.execute(sql: """
            CREATE VIRTUAL TABLE chatSearch USING fts5(
                text, prefix = '1 2', tokenize = "unicode61 remove_diacritics 2 categories 'L* N* Co M*'"
            )
            """)
        // Deleted text leaves the index itself, not only its rows; PRAGMA secure_delete then clears the freed pages.
        try database.execute(sql: "INSERT INTO chatSearch (chatSearch, rank) VALUES ('secure-delete', 1)")
    }

    // A chat's search key is its own, kept while the chat is kept: the chat table's rowid may change with a VACUUM.
    static func build(in database: Database) throws {
        try database.alter(table: "chat") { table in
            table.add(column: "searchKey", .integer)
        }
        try database.execute(sql: "UPDATE chat SET searchKey = rowid")
        try database.create(index: "chat_on_searchKey", on: "chat", columns: ["searchKey"], options: .unique)
        // Found chats are put newest activity first without reading each one's messages.
        try database.create(index: "message_on_chatID_time", on: "message", columns: ["chatID", "time"])
        try create(in: database)
        try database.execute(sql: """
            INSERT INTO chatSearch (rowid, text)
            SELECT (chat.searchKey << 32) + message.position + 1, umiSearchable(\(indexedText)) FROM message
            JOIN chat ON chat.id = message.chatID WHERE \(indexedText) != ''
            """)
        try database.execute(sql: """
            INSERT INTO chatSearch (rowid, text)
            SELECT searchKey << 32, umiSearchable(name) FROM chat WHERE name IS NOT NULL
            """)
        // Every way a chat's row goes takes its entries with it.
        try database.execute(sql: """
            CREATE TRIGGER chatSearchDelete AFTER DELETE ON chat BEGIN
                DELETE FROM chatSearch WHERE rowid BETWEEN old.searchKey << 32 AND (old.searchKey << 32) + \(lowBits);
            END
            """)
    }

    static func entryCount(in database: Database) throws -> Int {
        try Int.fetchOne(database, sql: "SELECT count(*) FROM chatSearch") ?? 0
    }

    // Read before a chat's row goes, so its entries can still be counted after.
    static func searchKey(ofKeptChat chatID: UUID, in database: Database) throws -> Int64? {
        try Int64.fetchOne(database, sql: "SELECT searchKey FROM chat WHERE id = ?", arguments: [chatID.uuidString])
    }

    static func entryCount(ofChat searchKey: Int64, in database: Database) throws -> Int {
        let first = nameEntry(ofChat: searchKey)
        let sql = "SELECT count(*) FROM chatSearch WHERE rowid BETWEEN ? AND ?"
        return try Int.fetchOne(database, sql: sql, arguments: [first, first + lowBits]) ?? 0
    }

    // Only the entries whose text changed are written: a save writes the chat's every message again, and a deleted
    // entry costs more than a kept one. A chat with no row is not kept, and its entries went with its row.
    static func update(chat chatID: UUID, in database: Database) throws {
        guard let key = try searchKey(ofChat: chatID, in: database) else { return }
        let first = nameEntry(ofChat: key)
        var wanted: [Int64: String] = [:]
        let rows = try Row.fetchAll(database, sql: """
            SELECT message.position, \(indexedText) AS text FROM message WHERE message.chatID = ?
            UNION ALL SELECT -1, name FROM chat WHERE id = ? AND name IS NOT NULL
            """, arguments: [chatID.uuidString, chatID.uuidString])
        for row in rows {
            let text: String = row["text"]
            let position: Int64 = row["position"]
            guard !text.isEmpty else { continue }
            wanted[first + position + 1] = searchable(text)
        }
        var indexed: [Int64: String] = [:]
        for row in try Row.fetchAll(database, sql: "SELECT rowid, text FROM chatSearch WHERE rowid BETWEEN ? AND ?",
                                    arguments: [first, first + lowBits]) {
            indexed[row["rowid"]] = row["text"]
        }
        for (entry, text) in indexed where wanted[entry] != text {
            try database.cachedStatement(sql: "DELETE FROM chatSearch WHERE rowid = ?").execute(arguments: [entry])
        }
        for (entry, text) in wanted where indexed[entry] != text {
            try database.cachedStatement(sql: "INSERT INTO chatSearch (rowid, text) VALUES (?, ?)")
                .execute(arguments: [entry, text])
        }
    }

    // Clear chat empties the index at once: deleting its entries one by one, as secure-delete does, takes minutes with
    // thousands of chats. The chats' rows are deleted after, and their trigger then finds nothing.
    static func empty(in database: Database) throws {
        try database.execute(sql: "DROP TABLE chatSearch")
        try create(in: database)
    }

    // A chat kept before it had a key gets the next one.
    private static func searchKey(ofChat chatID: UUID, in database: Database) throws -> Int64? {
        let id = chatID.uuidString
        let sql = "SELECT searchKey FROM chat WHERE id = ?"
        guard let row = try Row.fetchOne(database, sql: sql, arguments: [id]) else { return nil }
        if let key: Int64 = row["searchKey"] {
            return key
        }
        try database.execute(sql: """
            UPDATE chat SET searchKey = (SELECT COALESCE(MAX(searchKey), 0) + 1 FROM chat) WHERE id = ?
            """, arguments: [id])
        return try Int64.fetchOne(database, sql: sql, arguments: [id])
    }

    // A note stands for the empty text of the message it is attached to.
    private static let indexedText = """
        COALESCE((SELECT note.text FROM note WHERE note.messageID = message.id), message.text)
        """
}
