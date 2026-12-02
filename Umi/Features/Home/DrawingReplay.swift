import Foundation

// A click on a "Drew …" line: the drawing to say again, in the chat it was clicked in.
struct DrawingReplay {
    let drawingID: UUID
    let chatID: UUID
    let readsAloud: Bool
}

final class DrawingReplays {
    let stream: AsyncStream<DrawingReplay>
    private let continuation: AsyncStream<DrawingReplay>.Continuation

    init() {
        (stream, continuation) = AsyncStream.makeStream(of: DrawingReplay.self)
    }

    func send(_ replay: DrawingReplay) {
        continuation.yield(replay)
    }
}

extension Notch {
    // A click on a "Drew …" line: the turn stops any answer, as a new hold does, and says the drawing again.
    func replayDrawing(_ drawingID: UUID, in conversation: Conversation) {
        let replay = DrawingReplay(drawingID: drawingID, chatID: conversation.currentChatID, readsAloud: readsAloud)
        drawingReplays.send(replay)
    }
}
