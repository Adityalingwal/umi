import Foundation
import GRDB

// The exchanges a chat carries from the chat before it, kept apart from the chat's messages so they never show in the
// chat, its name or a search. They go with the chat's row.
nonisolated enum CarriedRows {
    static func replace(_ exchanges: [Exchange], ofChat chatID: UUID, in database: Database) throws {
        let chat = chatID.uuidString
        try database.execute(sql: "DELETE FROM carriedExchange WHERE chatID = ?", arguments: [chat])
        for (position, exchange) in exchanges.enumerated() {
            try database.execute(
                sql: """
                    INSERT INTO carriedExchange (chatID, position, question, answer, askedAt) VALUES (?, ?, ?, ?, ?)
                    """,
                arguments: [chat, position, exchange.question, exchange.answer, exchange.askedAt]
            )
        }
    }

    static func exchanges(ofChat chatID: UUID, in database: Database) throws -> [Exchange] {
        try Row.fetchAll(database, sql: """
            SELECT question, answer, askedAt FROM carriedExchange WHERE chatID = ? ORDER BY position
            """, arguments: [chatID.uuidString]).map { row in
            Exchange(question: row["question"], answer: row["answer"], askedAt: row["askedAt"])
        }
    }
}
