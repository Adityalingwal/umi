import Foundation

// The kept 3D model on the board: the chat that keeps it, and its title and id there. A question in another chat is
// told of it, and can change it.
struct ShownModel {
    let chatID: UUID
    let model: ChatDrawing
}
