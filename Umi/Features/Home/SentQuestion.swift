import Foundation

struct SentQuestion {
    let text: String
    let readsAloud: Bool
    // The chat current when Send or Return was pressed: the question goes there.
    let chatID: UUID
}
