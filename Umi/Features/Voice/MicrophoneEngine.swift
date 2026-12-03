import AVFoundation
import CoreAudio
import OSLog

nonisolated struct MicrophoneEngine: Sendable {
    private let engine = AVAudioEngine()
    private let microphone: HoldMicrophone
    private let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Umi", category: "Voice")

    init(microphone: HoldMicrophone) {
        self.microphone = microphone
    }

    @concurrent
    func start(yieldingTo continuation: AsyncThrowingStream<AudioChunk, any Error>.Continuation) async {
        let input = engine.inputNode
        if let device = microphone.device, !use(device, on: input) {
            continuation.finish(throwing: AudioSourceError.microphoneUnavailable)
            return
        }
        let format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else {
            logger.error("The microphone has no input format")
            continuation.finish(throwing: AudioSourceError.microphoneUnavailable)
            return
        }
        guard !Task.isCancelled else { return }
        input.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
            continuation.yield(AudioChunk(buffer))
        }
        do {
            try engine.start()
        } catch {
            logger.error("The microphone did not start: \(error.localizedDescription)")
            continuation.finish(throwing: AudioSourceError.microphoneUnavailable)
            return
        }
        if Task.isCancelled {
            stop()
            return
        }
        logger.notice("The hold records from the \(microphone.route.rawValue) microphone \(microphone.name)")
    }

    // The engine stops itself when the hardware format changes, as when the chosen microphone is unplugged.
    var stops: NotificationCenter.Notifications {
        NotificationCenter.default.notifications(named: .AVAudioEngineConfigurationChange, object: engine)
    }

    func stop() {
        engine.stop()
        engine.inputNode.removeTap(onBus: 0)
    }

    private func use(_ device: AudioDeviceID, on input: AVAudioInputNode) -> Bool {
        guard let unit = input.audioUnit else {
            logger.error("The microphone has no audio unit to choose a device on")
            return false
        }
        var device = device
        let status = AudioUnitSetProperty(
            unit, kAudioOutputUnitProperty_CurrentDevice, kAudioUnitScope_Global, 0, &device,
            UInt32(MemoryLayout<AudioDeviceID>.size)
        )
        guard status == noErr else {
            logger.error("The chosen microphone was not taken: \(status, privacy: .public)")
            return false
        }
        return true
    }
}
