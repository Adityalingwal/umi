struct MicrophoneSource: AudioSource {
    let permission: MicrophonePermission
    let choice: ChosenMicrophone

    func chunks() -> AsyncThrowingStream<AudioChunk, any Error> {
        let (stream, continuation) = AsyncThrowingStream.makeStream(of: AudioChunk.self)
        guard permission.currentAccess() == .allowed else {
            continuation.finish(throwing: AudioSourceError.microphoneNotAllowed)
            return stream
        }
        let microphone = MicrophoneEngine(microphone: choice.deviceForHold())
        let starting = Task {
            await microphone.start(yieldingTo: continuation)
        }
        let watching = Task {
            for await _ in microphone.stops {
                microphone.stop()
                continuation.finish(throwing: AudioSourceError.microphoneUnavailable)
                return
            }
        }
        continuation.onTermination = { _ in
            starting.cancel()
            watching.cancel()
            microphone.stop()
        }
        return stream
    }
}
