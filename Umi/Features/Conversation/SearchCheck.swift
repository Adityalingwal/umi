#if DEBUG
import GRDB

// A Debug-only check, at launch, that the SQLite Umi links can make the full-text index search will need (#134):
// a made-up Devanagari word with matras is found whole and by a prefix, in a database in memory, thrown away after.
nonisolated enum SearchCheck {
    struct Result: Sendable {
        let sqliteVersion: String
        let isFTS5Compiled: Bool
        // The made-up word stays one token, its matras inside it.
        let wordTokens: Int
        let wordMatches: Int
        let prefixMatches: Int
        // The same letters with other matras must not match.
        let otherMatrasMatches: Int
        let romanMatches: Int
    }

    // Keeps matras and viramas (marks, M*) inside a word, where the default splits a Devanagari word at each of them,
    // and folds case and accents for Roman Hindi.
    static let tokenizer = "unicode61 remove_diacritics 2 categories 'L* N* Co M*'"
    private static let word = "चिमकोरा"
    private static let prefix = "चिमको"
    private static let otherMatras = "चमकोरी"

    @concurrent
    static func run() async throws -> Result {
        let queue = try DatabaseQueue()
        return try await queue.write { database in
            try database.execute(sql: "CREATE VIRTUAL TABLE line USING fts5(text, tokenize = \"\(tokenizer)\")")
            try database.execute(sql: "CREATE VIRTUAL TABLE term USING fts5vocab(line, row)")
            try database.execute(sql: "INSERT INTO line (text) VALUES (?)", arguments: ["kal \(word) Dekhā"])
            return Result(
                sqliteVersion: try String.fetchOne(database, sql: "SELECT sqlite_version()") ?? "",
                isFTS5Compiled: try String.fetchAll(database, sql: "PRAGMA compile_options").contains("ENABLE_FTS5"),
                wordTokens: try count(database, "SELECT count(*) FROM term WHERE term = ?", word),
                wordMatches: try matches(database, "\"\(word)\""),
                prefixMatches: try matches(database, "\"\(prefix)\"*"),
                otherMatrasMatches: try matches(database, "\"\(otherMatras)\""),
                romanMatches: try matches(database, "dekha")
            )
        }
    }

    private static func matches(_ database: Database, _ query: String) throws -> Int {
        try count(database, "SELECT count(*) FROM line WHERE line MATCH ?", query)
    }

    private static func count(_ database: Database, _ sql: String, _ value: String) throws -> Int {
        try Int.fetchOne(database, sql: sql, arguments: [value]) ?? 0
    }
}
#endif
