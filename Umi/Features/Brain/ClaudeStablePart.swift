import CryptoKit
import Foundation

// What an API request holds that stays the same from one question of a chat to the next, in the order the API reads it
// for its cache: the tools, Umi's rules, the memory, the chat's note, then the earlier exchanges as turns, with the
// given files' texts first in the user turn they sit in. The files that came with the question itself are the start of
// the new user turn: the stable part ends with them, and the next request goes on in that same turn. The request body
// is made from this value and the rest of the new user turn, so what the test compares is what is sent.
nonisolated struct ClaudeStablePart {
    struct Block {
        let name: String
        // Nil for a system block; "user" or "assistant" for a turn.
        let role: String?
        let text: String
        let isMarked: Bool
        // The texts of the given files that open this user turn, before its words; the last exchange's mark covers
        // them.
        var files: [String] = []
    }

    // Sent for an answer whose stored text is empty, which the API refuses as a text block.
    private static let emptyAnswer = "(No answer text was kept.)"

    let tools: [[String: Any]]
    let blocks: [Block]
    // The given files that came with the question itself: first in the new user turn, the last of them marked.
    let newTurnFiles: [String]

    // Rules and memory are marked as the system's last blocks that change rarely; the last finished exchange is marked
    // so the next question reads the whole chat up to it. The note, when there is one, has no mark of its own.
    init(for question: BrainQuestion) {
        tools = ClaudeAPIWebTools.definitions
        var blocks = [
            Block(name: "rules", role: nil, text: UmiPrompt.withWebLookups, isMarked: true),
            Block(name: "memory", role: nil, text: question.memoryText, isMarked: true)
        ]
        if let note = question.chatNoteText {
            blocks.append(Block(name: "note", role: nil, text: note, isMarked: false))
        }
        let turns = question.previousChatExchanges.flatMap(Self.previousChatTurns)
            + question.earlierExchanges.flatMap(Self.ownTurns)
        let fileTexts = question.givenFileTexts
        // Two turns to an exchange; a place that is no exchange of the window means the new turn.
        let filesTurn = question.filesExchange.flatMap { $0 * 2 < turns.count ? $0 * 2 : nil }
        for (index, turn) in turns.enumerated() {
            blocks.append(Block(
                name: "earlier turn \(index + 1)", role: turn.role, text: turn.text, isMarked: index == turns.count - 1,
                files: index == filesTurn ? fileTexts : []
            ))
        }
        self.blocks = blocks
        newTurnFiles = filesTurn == nil ? fileTexts : []
    }

    // The new turn starts with these.
    var newTurnFileBlocks: [[String: Any]] {
        newTurnFiles.indices.map { Self.text(newTurnFiles[$0], withMark: $0 == newTurnFiles.count - 1) }
    }

    var system: [[String: Any]] {
        blocks.filter { $0.role == nil }.map { Self.json($0, withMark: true) }
    }

    var messages: [[String: Any]] {
        blocks.filter { $0.role != nil }.map { Self.message($0, withMark: true) }
    }

    // Every tool, system block and turn in cache order, each as the API gets it.
    func elements(withMarks: Bool) -> [[String: Any]] {
        let earlier = tools + blocks.map { block in
            block.role == nil ? Self.json(block, withMark: withMarks) : Self.message(block, withMark: withMarks)
        }
        guard !newTurnFiles.isEmpty else { return earlier }
        let opening = newTurnFiles.indices.map { index in
            Self.text(newTurnFiles[index], withMark: withMarks && index == newTurnFiles.count - 1)
        }
        return earlier + [["role": "user", "content": opening]]
    }

    // The bytes of the elements in cache order, one after another. Keys are sorted, so the same element is the same
    // bytes every time.
    func bytes(withMarks: Bool) throws -> Data {
        var bytes = Data()
        for element in elements(withMarks: withMarks) {
            bytes.append(try Self.serialized(element))
            bytes.append(UInt8(ascii: "\n"))
        }
        return bytes
    }

    var marks: Int {
        blocks.count { $0.isMarked } + (newTurnFiles.isEmpty ? 0 : 1)
    }

    // What the log keeps of this request to judge the next one of the chat: a digest of every block, never its words.
    // A turn's given files are a block of their own before its words, and the files of the new turn the last one, so
    // the same files digest the same wherever they sit.
    func cacheBlocks() throws -> [ClaudeCacheBlock] {
        var units: [ClaudeCacheBlock] = []
        for block in blocks {
            if !block.files.isEmpty {
                units.append(try Self.unit(named: "given files in \(block.name)", of: block.files))
            }
            var words = block
            words.files = []
            let element = block.role == nil
                ? Self.json(words, withMark: false) : Self.message(words, withMark: false)
            units.append(try Self.unit(named: block.name, of: element, isTurn: block.role != nil))
        }
        if !newTurnFiles.isEmpty {
            units.append(try Self.unit(named: "given files with this question", of: newTurnFiles))
        }
        return units
    }

    static func serialized(_ object: [String: Any]) throws -> Data {
        try JSONSerialization.data(withJSONObject: object, options: .sortedKeys)
    }

    private static func unit(named name: String, of files: [String]) throws -> ClaudeCacheBlock {
        try unit(named: name, of: ["content": files.map { text($0, withMark: false) }], isTurn: false)
    }

    private static func unit(named name: String, of element: [String: Any], isTurn: Bool) throws -> ClaudeCacheBlock {
        let digest = SHA256.hash(data: try serialized(element))
        return ClaudeCacheBlock(name: name, digest: digest.map { String(format: "%02x", $0) }.joined(), isTurn: isTurn)
    }

    private static func text(_ text: String, withMark: Bool) -> [String: Any] {
        var json: [String: Any] = ["type": "text", "text": text]
        if withMark {
            json["cache_control"] = ["type": "ephemeral", "ttl": "1h"]
        }
        return json
    }

    private static func json(_ block: Block, withMark: Bool) -> [String: Any] {
        text(block.text, withMark: withMark && block.isMarked)
    }

    private static func message(_ block: Block, withMark: Bool) -> [String: Any] {
        let files = block.files.map { text($0, withMark: false) }
        return ["role": block.role ?? "user", "content": files + [json(block, withMark: withMark)]]
    }

    private static func ownTurns(_ exchange: Exchange) -> [(role: String, text: String)] {
        turns(of: exchange, asking: "[\(BrainQuestion.dayAndTime(exchange.askedAt))]\n\(exchange.question)")
    }

    private static func previousChatTurns(_ exchange: Exchange) -> [(role: String, text: String)] {
        let day = BrainQuestion.dayAndTime(exchange.askedAt)
        return turns(
            of: exchange,
            asking: "[From the previous chat, before this chat started. \(day)]\n\(exchange.question)"
        )
    }

    private static func turns(of exchange: Exchange, asking question: String) -> [(role: String, text: String)] {
        let isEmpty = exchange.answer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        return [("user", question), ("assistant", isEmpty ? emptyAnswer : exchange.answer)]
    }
}
