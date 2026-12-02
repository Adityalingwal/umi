import OSLog

struct VoiceFollower {
    private let board: Board
    private let hideCursor: () -> Void
    private let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Umi", category: "Turn")

    init(board: Board, hideCursor: @escaping () -> Void) {
        self.board = board
        self.hideCursor = hideCursor
    }

    // `started` is called once, when the voice begins the first line, or at once for an answer with no voice.
    func follow(_ voice: SpokenAnswer, pointing: Pointing?, started: (() -> Void)? = nil) async {
        var hasStarted = false
        for await event in voice.events {
            guard !Task.isCancelled else { return }
            switch event {
            case .firstSound:
                hideCursor()
            case .piecesStarted(let count):
                if !hasStarted {
                    hasStarted = true
                    started?()
                }
                board.reveal(sentences: count)
            case .finished:
                hideCursor()
                board.answerEnded()
                pointing?.answerEnded()
                logger.notice("Answer finished")
            }
        }
    }

    func followToEnd(_ voice: SpokenAnswer, pointing: Pointing?, started: (() -> Void)? = nil) async {
        await follow(voice, pointing: pointing, started: started)
        guard voice.isSilent, !Task.isCancelled else { return }
        started?()
        endWithoutVoice(pointing: pointing)
    }

    // With the voice gone, nothing paces the board, so the rest of the drawing shows when the text ends.
    func endWithoutVoice(pointing: Pointing?) {
        hideCursor()
        board.reveal(sentences: .max)
        board.answerEnded()
        pointing?.answerEnded()
        logger.notice("Answer finished without the voice")
    }
}
