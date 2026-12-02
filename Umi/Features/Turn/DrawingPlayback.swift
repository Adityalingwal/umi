// A kept drawing said again: each step goes to the board with the voice piece its sentence is spoken in, so the board
// shows it as the voice reaches it, as the first time. Nothing is written into the chat.
struct DrawingPlayback {
    let board: Board
    let voice: SpokenAnswer

    func play(_ saved: SavedDrawing) {
        saved.drawing.definitions.forEach(board.addDefinitions)
        for step in saved.drawing.steps {
            board.add(step, piece: voice.pieceCount)
            voice.speak(step.say)
        }
    }
}
