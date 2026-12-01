import Foundation

// A message of a chat that the window's chat scrolls to and lights briefly, as a search result asks.
struct MessageToShow: Equatable {
    let chatID: UUID
    let messageID: UUID
}
