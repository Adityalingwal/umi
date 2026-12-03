import Foundation
import GRDB

// The memory's reads and writes on the shared database file. A note's words go to the file and nowhere else.
nonisolated struct MemoryDatabase: Sendable {
    private let queue: DatabaseQueue

    init(queue: DatabaseQueue) {
        self.queue = queue
    }

    func notes() async throws -> [MemoryNote] {
        try await queue.read { database in
            try Row.fetchAll(database, sql: "SELECT id, text, kind, savedAt FROM memoryNote ORDER BY id")
                .compactMap { row in
                    // A row with a kind this build does not know is left out.
                    guard let kind = MemoryKind(rawValue: row["kind"]) else { return nil }
                    return MemoryNote(id: row["id"], text: row["text"], kind: kind, savedAt: row["savedAt"])
                }
        }
    }

    func write(_ note: MemoryNote) async throws {
        try await queue.write { database in
            try database.execute(
                sql: """
                    INSERT INTO memoryNote (id, text, kind, savedAt) VALUES (?, ?, ?, ?)
                    ON CONFLICT(id) DO UPDATE SET text = excluded.text, kind = excluded.kind, savedAt = excluded.savedAt
                    """,
                arguments: [note.id, note.text, note.kind.rawValue, note.savedAt]
            )
        }
    }

    func delete(_ id: Int) async throws {
        try await queue.write { database in
            try database.execute(sql: "DELETE FROM memoryNote WHERE id = ?", arguments: [id])
        }
    }

    // Every note and every declined offer, in one write.
    func deleteAll() async throws {
        try await queue.write { database in
            try database.execute(sql: "DELETE FROM memoryNote")
            try database.execute(sql: "DELETE FROM memoryDeclinedOffer")
        }
    }

    func declined() async throws -> [DeclinedOffer] {
        try await queue.read { database in
            try Row.fetchAll(database, sql: "SELECT id, text, kind, declinedAt FROM memoryDeclinedOffer ORDER BY id")
                .compactMap { row in
                    guard let kind = MemoryKind(rawValue: row["kind"]) else { return nil }
                    return DeclinedOffer(id: row["id"], text: row["text"], kind: kind, declinedAt: row["declinedAt"])
                }
        }
    }

    func write(_ offer: DeclinedOffer) async throws {
        try await queue.write { database in
            try database.execute(
                sql: "INSERT OR REPLACE INTO memoryDeclinedOffer (id, text, kind, declinedAt) VALUES (?, ?, ?, ?)",
                arguments: [offer.id, offer.text, offer.kind.rawValue, offer.declinedAt]
            )
        }
    }

    func deleteDeclined(_ id: Int) async throws {
        try await queue.write { database in
            try database.execute(sql: "DELETE FROM memoryDeclinedOffer WHERE id = ?", arguments: [id])
        }
    }

    func deleteDeclined(withText text: String) async throws {
        try await queue.write { database in
            try database.execute(sql: "DELETE FROM memoryDeclinedOffer WHERE text = ?", arguments: [text])
        }
    }
}
