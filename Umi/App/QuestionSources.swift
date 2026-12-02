struct QuestionSources {
    let audio: any AudioSource
    let holds: AsyncStream<HoldEvent>
    let typed: AsyncStream<SentQuestion>
    let replays: AsyncStream<DrawingReplay>

    init(audio: any AudioSource, holds: AsyncStream<HoldEvent>, notch: Notch) {
        self.audio = audio
        self.holds = holds
        typed = notch.questions
        replays = notch.drawingReplays.stream
    }
}
