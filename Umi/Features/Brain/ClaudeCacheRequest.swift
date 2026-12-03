import Foundation

nonisolated struct ClaudeCacheBlock: Sendable, Equatable {
    let name: String
    let digest: String
    let isTurn: Bool
}

// What the log needs of one request's stable part: its chat and a digest of each block.
nonisolated struct ClaudeCacheRequest: Sendable {
    let chatID: UUID
    let blocks: [ClaudeCacheBlock]
    let marks: Int

    var turns: Int { blocks.count { $0.isTurn } }
}
