nonisolated struct MicrophoneDevice: Equatable, Hashable, Identifiable, Sendable {
    // The device's Core Audio UID, which stays the same across unplugging, restarts and reconnecting.
    let id: String
    let name: String
}
