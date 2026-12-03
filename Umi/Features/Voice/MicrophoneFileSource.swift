#if DEBUG
import OSLog

// The made-up microphone: the device is looked up and logged as for a real hold; only the samples come from the file.
struct MicrophoneFileSource: AudioSource {
    let choice: ChosenMicrophone
    let file: AudioFileSource
    private let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Umi", category: "Voice")

    init(choice: ChosenMicrophone, file: AudioFileSource) {
        self.choice = choice
        self.file = file
    }

    func chunks() -> AsyncThrowingStream<AudioChunk, any Error> {
        _ = choice.deviceForHold()
        logger.notice("The hold's samples come from the file, not from a microphone")
        return file.chunks()
    }
}
#endif
