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

    func deleteAll() async throws {
        try await queue.write { database in
            try database.execute(sql: "DELETE FROM memoryNote")
        }
    }
}
