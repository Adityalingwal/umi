import Foundation

final class TurnParts {
    var hearing: HoldHearing?
    var picture: Task<ScreenPicture, any Error>?
    var frontDocument: Task<FrontWindowDocument?, Never>?
    var answering: Task<Void, Never>?
    var speaking: SpokenAnswer?
    var pointing: Pointing?
    var trail: TrailDrawing?
    // The chat of the question being answered, once its words are in; it goes with the answer's voice.
    var questionChat: UUID?
    // Every user action that replaces a waiting click counts: a hold, a typed question, Esc, another click.
    var userActions = 0
    // Only Esc counts here: it ends a model being shown, where a new question only waits its turn.
    var escapes = 0

    // Umi is quiet when no hold is going, nothing is being said, and no drawing is being drawn: the one moment a job's
    // end or a ready model may be said.
    func isQuiet(board: Board) -> Bool {
        hearing == nil && speaking == nil && !board.isDrawing
    }

    func release(_ hearing: HoldHearing) {
        if self.hearing === hearing {
            self.hearing = nil
        }
    }

    func release(_ picture: Task<ScreenPicture, any Error>) {
        if self.picture == picture {
            self.picture = nil
        }
    }

    func release(_ frontDocument: Task<FrontWindowDocument?, Never>) {
        if self.frontDocument == frontDocument {
            self.frontDocument = nil
        }
    }

    func release(_ voice: SpokenAnswer) {
        voice.stop()
        if speaking === voice {
            speaking = nil
            questionChat = nil
        }
    }

    func stop() {
        answering?.cancel()
        answering = nil
        hearing?.cancel()
        hearing = nil
        picture?.cancel()
        picture = nil
        frontDocument?.cancel()
        frontDocument = nil
        speaking?.stop()
        speaking = nil
        pointing?.stop()
        pointing = nil
        trail?.stop()
        trail = nil
        questionChat = nil
    }
}
