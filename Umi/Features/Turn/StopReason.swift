enum StopReason {
    static func text(for error: any Error) -> String {
        switch error {
        case let error as SpeechError: "speech: \(error)"
        case let error as AudioSourceError: "audio: \(error)"
        case let error as ScreenError: "screen: \(error)"
        case let error as BrainError: "brain: \(error)"
        case let error as DrawingError: "drawing: \(error)"
        case let error as ModelError: "3D model: \(error.kind)"
        case let error as ModelSceneFailure: "3D model page: \(error)"
        default: "unexpected"
        }
    }
}
