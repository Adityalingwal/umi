import Foundation

// A 3D model said step by step: each step goes to the board with the voice piece its sentence is spoken in, so the
// board shows it as the voice reaches it. Used for a model that is ready and for a kept model shown again.
struct ModelPlayback {
    let board: Board
    let voice: SpokenAnswer

    func addSteps(_ sentences: [String]) {
        for sentence in sentences {
            board.add(DrawingStep(say: sentence, markup: ""), piece: voice.pieceCount)
            voice.speak(sentence)
        }
        board.endReading()
    }

    // The kept page runs in the board's closed box, as a new one does; its sentences come back once it is up.
    func play(_ title: String, page: ModelPage, forChat chatID: UUID) async throws {
        try Task.checkCancellation()
        let sentences = try await board.openModel(title, page: page.html, forChat: chatID)
        try Task.checkCancellation()
        addSteps(sentences)
    }
}
