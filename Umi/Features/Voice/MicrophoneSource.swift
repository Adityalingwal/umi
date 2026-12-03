struct MicrophoneSource: AudioSource {
    let permission: MicrophonePermission
    let choice: ChosenMicrophone

    func chunks() -> AsyncThrowingStream<AudioChunk, any Error> {
        let (stream, continuation) = AsyncThrowingStream.makeStream(of: AudioChunk.self)
        guard permission.currentAccess() == .allowed else {
            continuation.finish(throwing: AudioSourceError.microphoneNotAllowed)
            return stream
        }
        let microphone = MicrophoneEngine(device: choice.deviceForHold())
        let starting = Task {
            await microphone.start(yieldingTo: continuation)
        }
        continuation.onTermination = { _ in
            starting.cancel()
            microphone.stop()
        }
        return stream
    }
}
