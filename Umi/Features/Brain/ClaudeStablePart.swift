import CryptoKit
import Foundation

// What an API request holds that stays the same from one question of a chat to the next, in the order the API reads it
// for its cache: the tools, Umi's rules, the memory, the chat's note, then the earlier exchanges as turns. The request
// body is made from this value and the new user turn, so what the test compares is what is sent.
nonisolated struct ClaudeStablePart {
    struct Block {
        let name: String
        // Nil for a system block; "user" or "assistant" for a turn.
        let role: String?
        let text: String
        let isMarked: Bool
    }

    // Sent for an answer whose stored text is empty, which the API refuses as a text block.
    private static let emptyAnswer = "(No answer text was kept.)"

    let tools: [[String: Any]]
    let blocks: [Block]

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
        for (index, turn) in turns.enumerated() {
            blocks.append(Block(
                name: "earlier turn \(index + 1)", role: turn.role, text: turn.text, isMarked: index == turns.count - 1
            ))
        }
        self.blocks = blocks
    }

    var system: [[String: Any]] {
        blocks.filter { $0.role == nil }.map { Self.json($0, withMark: true) }
    }

    var messages: [[String: Any]] {
        blocks.filter { $0.role != nil }.map { Self.message($0, withMark: true) }
    }

    // Every tool, system block and turn in cache order, each as the API gets it.
    func elements(withMarks: Bool) -> [[String: Any]] {
        tools + blocks.map { block in
            block.role == nil ? Self.json(block, withMark: withMarks) : Self.message(block, withMark: withMarks)
        }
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
        blocks.count { $0.isMarked }
    }

    // What the log keeps of this request to judge the next one of the chat: a digest of every block, never its words.
    func cacheBlocks() throws -> [ClaudeCacheBlock] {
        try blocks.map { block in
            let element = block.role == nil ? Self.json(block, withMark: false) : Self.message(block, withMark: false)
            let digest = SHA256.hash(data: try Self.serialized(element))
            return ClaudeCacheBlock(
                name: block.name, digest: digest.map { String(format: "%02x", $0) }.joined(), isTurn: block.role != nil
            )
        }
    }

    static func serialized(_ object: [String: Any]) throws -> Data {
        try JSONSerialization.data(withJSONObject: object, options: .sortedKeys)
    }

    private static func json(_ block: Block, withMark: Bool) -> [String: Any] {
        var json: [String: Any] = ["type": "text", "text": block.text]
        if withMark, block.isMarked {
            json["cache_control"] = ["type": "ephemeral", "ttl": "1h"]
        }
        return json
    }

    private static func message(_ block: Block, withMark: Bool) -> [String: Any] {
        ["role": block.role ?? "user", "content": [json(block, withMark: withMark)]]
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
