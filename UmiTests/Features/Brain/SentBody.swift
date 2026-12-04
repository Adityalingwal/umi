import Foundation
import Testing
@testable import Umi

struct AskedChat {
    let conversation: Conversation
    let folder: URL
    let harbor: URL
    let first: QuestionPlace
    let withFiles: SentBody
}

struct SentBody {
    let data: Data
    let tools: [[String: Any]]
    let system: [[String: Any]]
    let messages: [[String: Any]]
    let cache: ClaudeCacheRequest

    init(data: Data, cache: ClaudeCacheRequest) throws {
        self.data = data
        self.cache = cache
        let body = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        tools = try #require(body["tools"] as? [[String: Any]])
        system = try #require(body["system"] as? [[String: Any]])
        messages = try #require(body["messages"] as? [[String: Any]])
    }

    // Raw bytes written with sorted keys: a body written in dictionary order differs from its own sorted form.
    var isSortedKeyEncoded: Bool {
        guard let object = try? JSONSerialization.jsonObject(with: data),
              let sorted = try? JSONSerialization.data(withJSONObject: object, options: .sortedKeys) else {
            return false
        }
        return sorted == data
    }

    // Everything before the new user turn, as sent.
    func stablePart(withMarks: Bool) throws -> Data {
        var bytes = Data()
        for var element in tools + system + messages.dropLast() {
            if !withMarks {
                element = Self.strippingMarks(element)
            }
            bytes.append(try JSONSerialization.data(withJSONObject: element, options: .sortedKeys))
            bytes.append(UInt8(ascii: "\n"))
        }
        return bytes
    }

    // The stable part by its content blocks, one line each, so a turn that goes on after some blocks can be compared
    // with the same turn that was still open: the new turn counts only through its leading given files.
    func stableBlocks(withMarks: Bool) throws -> Data {
        var bytes = Data()
        func add(_ element: Any) throws {
            var object = element
            if !withMarks, let block = element as? [String: Any] {
                object = Self.strippingMarks(block)
            }
            bytes.append(try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys, .fragmentsAllowed]))
            bytes.append(UInt8(ascii: "\n"))
        }
        for element in tools + system {
            try add(element)
        }
        for (index, message) in messages.enumerated() {
            try add(message["role"] as Any)
            let isNewTurn = index == messages.count - 1
            for block in Self.content(of: message).prefix(while: { !isNewTurn || Self.isGivenFile($0) }) {
                try add(block)
            }
        }
        return bytes
    }

    func newTurnFiles() -> [[String: Any]] {
        Self.content(of: messages.last ?? [:]).filter(Self.isGivenFile)
    }

    func texts(ofMessage index: Int) -> [String] {
        Self.content(of: messages[index]).compactMap { $0["text"] as? String }
    }

    static func hasMark(_ block: [String: Any]) -> Bool {
        block["cache_control"] != nil
    }

    private static func content(of message: [String: Any]) -> [[String: Any]] {
        message["content"] as? [[String: Any]] ?? []
    }

    private static func isGivenFile(_ block: [String: Any]) -> Bool {
        (block["text"] as? String)?.hasPrefix("The user gave the file") == true
    }

    // The new turn holds the one mark of its given files, when it opens with some.
    func expectMarks(inNewTurn newTurnMarks: Int = 0) {
        func marks(_ element: Any) -> Int {
            switch element {
            case let object as [String: Any]:
                (object["cache_control"] == nil ? 0 : 1) + object.values.reduce(0) { $0 + marks($1) }
            case let array as [Any]:
                array.reduce(0) { $0 + marks($1) }
            default:
                0
            }
        }
        #expect(marks(system[0]) == 1)
        #expect(marks(system[1]) == 1)
        #expect(system.count == 3 ? marks(system[2]) == 0 : true)
        let earlier = messages.dropLast()
        #expect(marks(earlier.last as Any) == (earlier.isEmpty ? 0 : 1))
        #expect(marks(Array(earlier.dropLast())) == 0)
        #expect(marks(messages.last as Any) == newTurnMarks)
        #expect(marks(tools) == 0)
        #expect(marks(system) + marks(messages) <= 4)
    }

    private static func strippingMarks(_ element: [String: Any]) -> [String: Any] {
        var stripped = element
        stripped["cache_control"] = nil
        if let content = element["content"] as? [[String: Any]] {
            stripped["content"] = content.map(strippingMarks)
        }
        return stripped
    }
}
