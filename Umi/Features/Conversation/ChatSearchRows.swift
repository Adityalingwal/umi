import Foundation
import GRDB

// How the search index is read: the chats holding every word, newest activity first, and for the ones shown, their name
// and best line with the matches marked.
nonisolated enum ChatSearchRows {
    static let shownCount = 50
    // About one line and a half of the left column.
    private static let lineWords = 8

    private struct FoundChat {
        let key: Int64
        let id: UUID
        let lastActivity: Date
    }

    static func search(
        _ query: ChatSearchQuery,
        in database: Database
    ) throws -> (found: Int, shown: [ChatSearchResult]) {
        let (foundCount, shown) = try foundChats(query, in: database)
        guard !shown.isEmpty else { return (foundCount, []) }
        let keys = shown.map(\.key)
        let best = try bestLineEntries(of: keys, query: query, in: database)
        let marked = try markedEntries(keys.map(ChatSearchIndex.nameEntry(ofChat:)) + best, query: query, in: database)
        let summaries = try summaries(of: shown, in: database)
        var lines: [Int64: ChatSearchResult.Line] = [:]
        for entry in best {
            let key = ChatSearchIndex.searchKey(ofEntry: entry)
            guard let text = marked[entry]?.line, let position = ChatSearchIndex.position(ofEntry: entry),
                  let messageID = try messageID(atPosition: position, ofChatWithKey: key, in: database) else {
                continue
            }
            lines[key] = ChatSearchResult.Line(messageID: messageID, text: text)
        }
        let results = shown.compactMap { chat -> ChatSearchResult? in
            guard let summary = summaries[chat.key] else { return nil }
            let name = marked[ChatSearchIndex.nameEntry(ofChat: chat.key)]?.whole
            return ChatSearchResult(chat: summary, name: name ?? MarkedText(plain: summary.name), line: lines[chat.key])
        }
        return (foundCount, results)
    }

    // INTERSECT keeps each chat once; one word alone needs DISTINCT for that. Only the shown chats are read, and the
    // rest only counted: a common word finds most chats.
    private static func foundChats(
        _ query: ChatSearchQuery,
        in database: Database
    ) throws -> (count: Int, shown: [FoundChat]) {
        let perWord = "SELECT rowid >> 32 FROM chatSearch WHERE chatSearch MATCH ?"
        let matched = query.words.count == 1
            ? "SELECT DISTINCT rowid >> 32 FROM chatSearch WHERE chatSearch MATCH ?"
            : Array(repeating: perWord, count: query.words.count).joined(separator: " INTERSECT ")
        let rows = try Row.fetchAll(database, sql: """
            WITH matched(searchKey) AS (\(matched))
            SELECT chat.searchKey, chat.id, (SELECT MAX(time) FROM message WHERE chatID = chat.id) AS lastActivity,
                count(*) OVER () AS found
            FROM chat JOIN matched ON matched.searchKey = chat.searchKey
            ORDER BY lastActivity DESC, chat.id DESC LIMIT \(shownCount)
            """, arguments: StatementArguments(query.wordMatches))
        let shown = rows.compactMap { row -> FoundChat? in
            guard let id = UUID(uuidString: row["id"]), let lastActivity: Date = row["lastActivity"] else { return nil }
            return FoundChat(key: row["searchKey"], id: id, lastActivity: lastActivity)
        }
        return (rows.first?["found"] ?? 0, shown)
    }

    // The message entry of each chat that matches the most words best, by the index's own rank.
    private static func bestLineEntries(
        of keys: [Int64],
        query: ChatSearchQuery,
        in database: Database
    ) throws -> [Int64] {
        try Int64.fetchAll(database, sql: """
            SELECT rowid FROM (
                SELECT rowid, MIN(rank) FROM chatSearch
                WHERE chatSearch MATCH ? AND (rowid >> 32) IN (\(placeholders(keys.count)))
                    AND (rowid & 4294967295) != 0
                GROUP BY rowid >> 32
            )
            """, arguments: StatementArguments([query.anyWordMatch] + keys))
    }

    // Each entry asked for that matched, whole (for a name) and as a short piece around the match (for a line). Only a
    // name that matched is marked: a chat listed by its first words shows them unmarked, and its line shows the match.
    // "+rowid" keeps the index from running the match once per entry asked for, which a three-letter last word makes
    // slow; the match runs once and the entries are picked from it.
    private static func markedEntries(
        _ entries: [Int64],
        query: ChatSearchQuery,
        in database: Database
    ) throws -> [Int64: (whole: MarkedText, line: MarkedText)] {
        let rows = try Row.fetchAll(database, sql: """
            SELECT rowid, highlight(chatSearch, 0, ?, ?) AS whole,
                snippet(chatSearch, 0, ?, ?, '…', \(lineWords)) AS line
            FROM chatSearch WHERE chatSearch MATCH ? AND +rowid IN (\(placeholders(entries.count)))
            """, arguments: StatementArguments(markers + markers + [query.anyWordMatch] + entries))
        var marked: [Int64: (whole: MarkedText, line: MarkedText)] = [:]
        for row in rows {
            marked[row["rowid"]] = (MarkedText(marked: row["whole"]), MarkedText(marked: row["line"]))
        }
        return marked
    }

    private static func messageID(
        atPosition position: Int,
        ofChatWithKey key: Int64,
        in database: Database
    ) throws -> UUID? {
        try String.fetchOne(database, sql: """
            SELECT message.id FROM message JOIN chat ON chat.id = message.chatID
            WHERE chat.searchKey = ? AND message.position = ?
            """, arguments: [key, position]).flatMap(UUID.init(uuidString:))
    }

    // As the left column lists them: by name, or by the first words of the first question.
    private static func summaries(of chats: [FoundChat], in database: Database) throws -> [Int64: ChatSummary] {
        let rows = try Row.fetchAll(database, sql: """
            SELECT chat.searchKey, chat.name,
                (SELECT COALESCE((SELECT note.text FROM note WHERE note.messageID = message.id), message.text)
                    FROM message WHERE chatID = chat.id ORDER BY author != 'user', position LIMIT 1) AS first
            FROM chat WHERE chat.searchKey IN (\(placeholders(chats.count)))
            """, arguments: StatementArguments(chats.map(\.key)))
        let found = Dictionary(chats.map { ($0.key, $0) }) { first, _ in first }
        var summaries: [Int64: ChatSummary] = [:]
        for row in rows {
            let key: Int64 = row["searchKey"]
            guard let chat = found[key] else { continue }
            summaries[key] = ChatSummary(
                id: chat.id, firstWords: row["first"] ?? "", givenName: row["name"], lastActivity: chat.lastActivity
            )
        }
        return summaries
    }

    private static let markers = [MarkedText.matchStart, MarkedText.matchEnd]

    private static func placeholders(_ count: Int) -> String {
        Array(repeating: "?", count: count).joined(separator: ", ")
    }
}
