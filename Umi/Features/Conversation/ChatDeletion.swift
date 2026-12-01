import Foundation

// What one chat's deletion took from the store, and what was left of it after, for the log: counts only.
nonisolated struct ChatDeletion: Sendable {
    let held: (messages: Int, searchEntries: Int)
    let left: (messages: Int, searchEntries: Int)
}
