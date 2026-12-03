import Foundation

nonisolated struct MemoryNote: Identifiable, Equatable, Sendable {
    let id: Int
    var text: String
    var kind: MemoryKind
    let savedAt: Date

    // One plain line, with no angle bracket, so a note's words are never read as a tag and never end the memory block.
    static func clean(_ text: String) -> String {
        text.components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
            .replacing("<", with: "‹")
            .replacing(">", with: "›")
    }
}
