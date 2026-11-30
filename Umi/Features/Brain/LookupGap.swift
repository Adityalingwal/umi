// Words a brain writes before it looks something up and the answer after it are one answer, kept apart by a space.
nonisolated struct LookupGap {
    private var hasText = false
    private var isAfterTool = false

    mutating func toolStarted() {
        isAfterTool = true
    }

    mutating func pieces(for piece: String) -> [String] {
        defer {
            hasText = true
            isAfterTool = false
        }
        return isAfterTool && hasText ? [" ", piece] : [piece]
    }
}
