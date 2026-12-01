import Foundation

// What the left column shows of a chat beside its name: its pin, whether it is archived, and the dot.
nonisolated struct ChatMarks: Equatable, Sendable {
    // The order it was pinned in, the first pin lowest; nil when it is not pinned.
    var pinOrder: Int?
    var isArchived = false
    // Something new landed in it while the open window did not show it.
    var hasDot = false

    var isPinned: Bool {
        pinOrder != nil
    }
}
