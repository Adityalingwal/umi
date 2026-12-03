import Foundation
import GRDB

// How a chat's messages and the things attached to them are written to and read from their rows.
nonisolated enum ChatRows {
    // A chat with no message is not kept. Each save writes the chat's messages again, in one transaction, under
    // the ids they already have.
    static func replace(_ messages: [ChatMessage], ofChat chatID: UUID, in database: Database) throws {
        let chat = chatID.uuidString
        guard let first = messages.first else {
            try database.execute(sql: "DELETE FROM chat WHERE id = ?", arguments: [chat])
            return
        }
        try database.execute(
            sql: "INSERT INTO chat (id, created) VALUES (?, ?) ON CONFLICT(id) DO NOTHING",
            arguments: [chat, first.time]
        )
        try database.execute(sql: "DELETE FROM message WHERE chatID = ?", arguments: [chat])
        for (position, message) in messages.enumerated() {
            try insert(message, position: position, chat: chat, database: database)
        }
    }

    // Written apart from the chat's row: the old chat is taken in before this column exists, and it has no name.
    static func setName(_ name: String?, ofChat chatID: UUID, in database: Database) throws {
        try database.execute(sql: "UPDATE chat SET name = ? WHERE id = ?", arguments: [name, chatID.uuidString])
    }

    // Written apart from the chat's row too, for the same reason as the name.
    static func setMarks(_ marks: ChatMarks, ofChat chatID: UUID, in database: Database) throws {
        try database.execute(
            sql: "UPDATE chat SET pinOrder = ?, isArchived = ?, hasDot = ? WHERE id = ?",
            arguments: [marks.pinOrder, marks.isArchived, marks.hasDot, chatID.uuidString]
        )
    }

    static func deleteAllChats(in database: Database) throws {
        try database.execute(sql: "DELETE FROM chat")
    }

    // Its messages and everything attached to them go with its row (the foreign keys), and its search entries (a
    // trigger).
    static func deleteChat(_ chatID: UUID, in database: Database) throws {
        try database.execute(sql: "DELETE FROM chat WHERE id = ?", arguments: [chatID.uuidString])
    }

    // Every kept chat with what the left column shows of it, newest activity first.
    static func summaries(in database: Database) throws -> [ChatSummary] {
        let rows = try Row.fetchAll(database, sql: """
            SELECT chat.id, chat.name, chat.pinOrder, chat.isArchived, chat.hasDot,
                (SELECT COALESCE((SELECT note.text FROM note WHERE note.messageID = message.id), message.text)
                    FROM message WHERE chatID = chat.id ORDER BY author != 'user', position LIMIT 1) AS first,
                (SELECT MAX(time) FROM message WHERE chatID = chat.id) AS lastActivity
            FROM chat ORDER BY lastActivity DESC
            """)
        return rows.compactMap { row in
            guard let id = UUID(uuidString: row["id"]), let lastActivity: Date = row["lastActivity"] else { return nil }
            let marks = ChatMarks(pinOrder: row["pinOrder"], isArchived: row["isArchived"], hasDot: row["hasDot"])
            return ChatSummary(
                id: id, firstWords: row["first"] ?? "", givenName: row["name"], lastActivity: lastActivity, marks: marks
            )
        }
    }

    // The kept pictures some kept message still points to.
    static func keptPicturePaths(in database: Database) throws -> Set<String> {
        Set(try String.fetchAll(database, sql: "SELECT keptPicture FROM sentFile WHERE keptPicture IS NOT NULL"))
    }

    // The files of the drawings some kept message still points to, as paths inside the chats store's folder.
    static func keptDrawingPaths(in database: Database) throws -> Set<String> {
        let rows = try Row.fetchAll(database, sql: """
            SELECT message.chatID, drawing.id, drawing.isModel
            FROM drawing JOIN message ON message.id = drawing.messageID
            """)
        return Set(rows.compactMap { row -> String? in
            guard let chat = UUID(uuidString: row["chatID"]), let drawing = UUID(uuidString: row["id"]) else {
                return nil
            }
            return ChatStore.drawingPath(of: drawing, inChat: chat, isModel: row["isModel"])
        })
    }

    // Nil when the current chat was still empty at quit, and so was not kept.
    static func keptCurrentChatID(in database: Database) throws -> UUID? {
        try String.fetchOne(database, sql: """
            SELECT currentChat.chatID FROM currentChat JOIN chat ON chat.id = currentChat.chatID LIMIT 1
            """).flatMap(UUID.init(uuidString:))
    }

    // The current chat may still be empty, and so not kept: it is recorded without a chat row.
    static func setCurrentChat(_ chatID: UUID, in database: Database) throws {
        try database.execute(sql: "DELETE FROM currentChat")
        try database.execute(sql: "INSERT INTO currentChat (chatID) VALUES (?)", arguments: [chatID.uuidString])
    }

    private static func insert(_ message: ChatMessage, position: Int, chat: String, database: Database) throws {
        try database.cachedStatement(sql: """
            INSERT INTO message (id, chatID, position, author, text, time, way, jobID)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?)
            """).execute(arguments: [
                message.id.uuidString, chat, position, message.author.rawValue, message.text, message.time,
                message.way.rawValue, message.madeFiles?.jobID.uuidString
            ])
        let id = message.id.uuidString
        for (index, file) in message.files.enumerated() {
            try database.cachedStatement(sql: """
                INSERT INTO sentFile (id, messageID, position, name, place) VALUES (?, ?, ?, ?, ?)
                """).execute(arguments: [file.id.uuidString, id, index, file.name, file.place?.path])
            // Written apart: the old chat is taken in before this column exists, and it has no kept picture.
            if let keptPicture = file.keptPicture {
                try database.cachedStatement(sql: "UPDATE sentFile SET keptPicture = ? WHERE id = ?")
                    .execute(arguments: [keptPicture, file.id.uuidString])
            }
        }
        for (index, source) in message.sources.enumerated() {
            try database.cachedStatement(sql: """
                INSERT INTO answerSource (id, messageID, position, address, siteName) VALUES (?, ?, ?, ?, ?)
                """).execute(arguments: [
                    source.id.uuidString, id, index, source.address.absoluteString, source.siteName
                ])
        }
        if let note = message.note {
            try database.cachedStatement(sql: "INSERT INTO note (id, messageID, position, text) VALUES (?, ?, 0, ?)")
                .execute(arguments: [note.id.uuidString, id, note.text])
        }
        if let drawing = message.drawing {
            try database.cachedStatement(sql: """
                INSERT INTO drawing (id, messageID, position, title, isModel) VALUES (?, ?, 0, ?, ?)
                """).execute(arguments: [drawing.id.uuidString, id, drawing.title, drawing.isModel])
        }
        for (index, line) in message.memoryLines.enumerated() {
            try database.cachedStatement(sql: """
                INSERT INTO memoryLine (id, messageID, position, text) VALUES (?, ?, ?, ?)
                """).execute(arguments: [UUID().uuidString, id, index, line])
        }
        for (index, file) in (message.madeFiles?.files ?? []).enumerated() {
            try database.cachedStatement(sql: """
                INSERT INTO madeFile (id, messageID, position, name) VALUES (?, ?, ?, ?)
                """).execute(arguments: [file.id.uuidString, id, index, file.name])
        }
    }

    // A row with a value this build does not know is left out, as is anything attached to it.
    static func messages(ofChat chatID: UUID, in database: Database) throws -> [ChatMessage] {
        let chat = chatID.uuidString
        let files = try attachments("sentFile", ofChat: chat, database: database) { row in
            UUID(uuidString: row["id"]).map { id in
                SentFile(
                    id: id,
                    name: row["name"],
                    place: (row["place"] as String?).map { URL(filePath: $0) },
                    keptPicture: row["keptPicture"]
                )
            }
        }
        let sources = try attachments("answerSource", ofChat: chat, database: database) { row in
            UUID(uuidString: row["id"]).flatMap { id in
                AnswerSource(id: id, address: row["address"], siteName: row["siteName"])
            }
        }
        let madeFiles = try attachments("madeFile", ofChat: chat, database: database) { row in
            UUID(uuidString: row["id"]).map { MadeFiles.File(id: $0, name: row["name"]) }
        }
        let notes = try attachments("note", ofChat: chat, database: database) { row in
            UUID(uuidString: row["id"]).map { ChatNote(id: $0, text: row["text"]) }
        }
        let drawings = try attachments("drawing", ofChat: chat, database: database) { row in
            UUID(uuidString: row["id"]).map { ChatDrawing(id: $0, title: row["title"], isModel: row["isModel"]) }
        }
        let memoryLines = try attachments("memoryLine", ofChat: chat, database: database) { row in
            row["text"] as String?
        }
        let rows = try Row.fetchAll(database, sql: """
            SELECT id, author, text, time, way, jobID FROM message WHERE chatID = ? ORDER BY position
            """, arguments: [chat])
        return rows.compactMap { row in
            let key: String = row["id"]
            let job: String? = row["jobID"]
            let jobID = job.flatMap(UUID.init(uuidString:))
            guard let id = UUID(uuidString: key),
                  let author = ChatMessage.Author(rawValue: row["author"]),
                  let way = ChatMessage.Way(rawValue: row["way"]),
                  (job == nil) == (jobID == nil) else { return nil }
            return ChatMessage(
                id: id, author: author, text: row["text"], time: row["time"], way: way, isFailureLine: false,
                files: files[key] ?? [],
                madeFiles: jobID.map { MadeFiles(jobID: $0, files: madeFiles[key] ?? []) },
                sources: sources[key] ?? [],
                note: notes[key]?.first,
                drawing: drawings[key]?.first,
                memoryLines: memoryLines[key] ?? []
            )
        }
    }

    // The things of one kind attached to a chat's messages, by message id, in their order.
    private static func attachments<Thing>(
        _ table: String,
        ofChat chat: String,
        database: Database,
        thing: (Row) -> Thing?
    ) throws -> [String: [Thing]] {
        let rows = try Row.fetchAll(database, sql: """
            SELECT \(table).* FROM \(table) JOIN message ON message.id = \(table).messageID
            WHERE message.chatID = ? ORDER BY \(table).messageID, \(table).position
            """, arguments: [chat])
        var things: [String: [Thing]] = [:]
        for row in rows {
            guard let found = thing(row) else { continue }
            things[row["messageID"], default: []].append(found)
        }
        return things
    }
}
