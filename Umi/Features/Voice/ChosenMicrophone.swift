import CoreAudio
import Foundation
import Observation
import OSLog

@Observable
final class ChosenMicrophone {
    private static let name = "microphone"
    private static let idName = "id"
    private static let deviceName = "name"

    // Nil is "System default". The name is kept so the notch can say which microphone is gone.
    private(set) var saved: MicrophoneDevice?
    private(set) var devices: [MicrophoneDevice] = []
    private var isListed = false

    @ObservationIgnored let fallbackLines: AsyncStream<String?>
    @ObservationIgnored private let fallbackContinuation: AsyncStream<String?>.Continuation
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let source: MicrophoneDevices
    @ObservationIgnored private let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Umi", category: "Voice")

    init(defaults: UserDefaults, source: MicrophoneDevices) {
        self.defaults = defaults
        self.source = source
        saved = defaults.dictionary(forKey: Self.name).flatMap { saved in
            guard let id = saved[Self.idName] as? String,
                  let name = saved[Self.deviceName] as? String else { return nil }
            return MicrophoneDevice(id: id, name: name)
        }
        (fallbackLines, fallbackContinuation) = AsyncStream.makeStream(of: String?.self)
    }

    // A chosen microphone the list does not have now, so the page still shows what is chosen.
    var missingChoice: MicrophoneDevice? {
        guard isListed else { return nil }
        return saved.flatMap { saved in devices.contains { $0.id == saved.id } ? nil : saved }
    }

    func refresh() {
        devices = source.inputs()
        isListed = true
        logger.notice("The microphone list shows \(self.devices.count, privacy: .public) input devices")
    }

    func choose(_ device: MicrophoneDevice?) {
        guard device != saved else { return }
        saved = device
        if let device {
            defaults.set([Self.idName: device.id, Self.deviceName: device.name], forKey: Self.name)
        } else {
            defaults.removeObject(forKey: Self.name)
        }
        logger.notice("The microphone choice is now \(device == nil ? "System default" : "a device", privacy: .public)")
    }

    // Looked up at each hold and nowhere else. Each hold publishes its line, or none, so an earlier line is cleared.
    // A chosen microphone that is gone falls back to the system default for this hold, with one line in the notch,
    // and is used again from the hold after it comes back.
    func deviceForHold() -> HoldMicrophone {
        let defaultName = source.systemDefault()?.name ?? "the system default"
        let systemDefault = HoldMicrophone(device: nil, name: defaultName, route: .systemDefault)
        guard let saved else {
            logger.notice("No microphone is chosen: the hold will use the system default")
            fallbackContinuation.yield(nil)
            return systemDefault
        }
        if let device = source.audioDeviceID(forUID: saved.id) {
            logger.notice("The chosen microphone was found")
            fallbackContinuation.yield(nil)
            return HoldMicrophone(device: device, name: saved.name, route: .chosen)
        }
        logger.notice("The chosen microphone \(saved.name) is gone: the hold will use the default \(defaultName)")
        fallbackContinuation.yield("\(saved.name) not found, using \(defaultName)")
        return systemDefault
    }
}
