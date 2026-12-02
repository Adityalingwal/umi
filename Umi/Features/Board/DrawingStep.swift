nonisolated struct DrawingStep: Sendable {
    let say: String
    // One top-level step group of the drawing, already cleaned.
    let markup: String
}
