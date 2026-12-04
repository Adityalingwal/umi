import Foundation

// What the API's cache should hold for each chat, from the last request of that chat whose stream started. In memory
// only, never saved; counts, sizes and block names only, never words.
nonisolated struct ClaudeCacheExpectations {
    // The API drops a cache entry an hour after its last use.
    private static let lifetime = TimeInterval(3_600)

    struct Judgement {
        let expected: Int
        let read: Int
        let written: Int
        let reason: String

        var isShort: Bool { read < expected }
    }

    private struct Last {
        let blocks: [ClaudeCacheBlock]
        let cachedSize: Int
        let time: Date
    }

    private var last: [UUID: Last] = [:]

    // The usage is the stream's start event: an answer that looked something up reports larger counts at its end, for
    // the extra calls it made, which would not be the size of this request's cache.
    mutating func judge(
        _ request: ClaudeCacheRequest, started usage: ClaudeAPIUsage, at now: Date = .now
    ) -> Judgement {
        let earlier = last[request.chatID]
        last[request.chatID] = Last(blocks: request.blocks, cachedSize: usage.cacheRead + usage.cacheWrite, time: now)
        guard let earlier else {
            return Judgement(expected: 0, read: usage.cacheRead, written: usage.cacheWrite, reason: "first question")
        }
        let reason: String
        var expected = 0
        if now.timeIntervalSince(earlier.time) >= Self.lifetime {
            reason = "over an hour since the last request"
        } else if let first = Self.firstDifference(earlier.blocks, request.blocks) {
            reason = first
        } else {
            reason = "the last request's stable part is an unchanged start of this one"
            expected = earlier.cachedSize
        }
        return Judgement(expected: expected, read: usage.cacheRead, written: usage.cacheWrite, reason: reason)
    }

    // Nil when every block of the last request is the start of this one. Blocks are the same by their digest: the given
    // files that were the new turn's start in the last request are those of a turn in this one, under another name.
    private static func firstDifference(_ earlier: [ClaudeCacheBlock], _ now: [ClaudeCacheBlock]) -> String? {
        for (index, block) in earlier.enumerated() {
            guard index < now.count else { return "\(block.name) is gone" }
            if now[index].digest != block.digest {
                return "\(now[index].name) changed"
            }
        }
        return nil
    }
}
