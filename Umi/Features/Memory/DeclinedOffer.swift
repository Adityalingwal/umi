import Foundation

// An offer the user did not keep: it is not offered again, and is shown on the Memory page under "Not kept".
nonisolated struct DeclinedOffer: Identifiable, Equatable, Sendable {
    let id: Int
    let text: String
    let kind: MemoryKind
    let declinedAt: Date
}
