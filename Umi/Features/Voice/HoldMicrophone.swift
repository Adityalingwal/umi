import CoreAudio

nonisolated struct HoldMicrophone: Sendable {
    enum Route: String, Sendable {
        case chosen = "chosen"
        case systemDefault = "system default"
    }

    // Nil records from the system default.
    let device: AudioDeviceID?
    let name: String
    let route: Route
}
