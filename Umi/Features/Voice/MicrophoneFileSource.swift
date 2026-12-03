#if DEBUG
// The made-up microphone: the device is looked up and logged as for a real hold; only the samples come from the file.
struct MicrophoneFileSource: AudioSource {
    let choice: ChosenMicrophone
    let file: AudioFileSource

    func chunks() -> AsyncThrowingStream<AudioChunk, any Error> {
        _ = choice.deviceForHold()
        return file.chunks()
    }
}
#endif
