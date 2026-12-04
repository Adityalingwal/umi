import Foundation

protocol Brain {
    func answer(_ question: BrainQuestion) -> AsyncThrowingStream<String, any Error>
    // The second call of a 3D model: its answer is the HTML page.
    func makeModel(_ request: ModelRequest) -> AsyncThrowingStream<String, any Error>
    // The brain as it is now, for every call of one question: a change in Settings does not move a question that began.
    func picked() -> any Brain
    // Where the app changes the chat in use: a brain that keeps one conversation per chat lets go of another chat's.
    func chatInUseChanged(to chatID: UUID)
}

extension Brain {
    func picked() -> any Brain {
        self
    }

    func chatInUseChanged(to chatID: UUID) {}
}
