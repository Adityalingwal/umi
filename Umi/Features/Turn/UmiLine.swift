enum UmiLine {
    static let couldNotHear = "Couldn't hear you, say it again"
    static let documentNotRead = "I couldn't read that document, so I can answer only from what's on the screen."
    private static let couldNotDraw = "Sorry, I couldn't make that drawing."
    private static let couldNotMakeModel = "Sorry, I couldn't make that 3D model."
    static let couldNotShowModel = "Sorry, I couldn't show that 3D model."

    private static let somethingWentWrong = "Something went wrong. Please try again."
    private static let noInternet = "Umi can't reach the internet. Check your connection and try again."

    // Umi says this itself: #108 found the brains do not say a file had no text.
    static func cannotRead(_ files: [GivenFiles.CannotRead], anyRead: Bool) -> String? {
        guard !files.isEmpty else { return nil }
        let reasons = files.map(reason).joined(separator: "; ")
        return anyRead ? "\(reasons)." : "\(reasons), so I'm answering from the screen."
    }

    private static func reason(_ file: GivenFiles.CannotRead) -> String {
        switch file.problem {
        case .kind: "\(file.name) is a kind of file I can't read"
        case .noText: "\(file.name) has no text I can read"
        case .tooManyPages: "\(file.name) is longer than a hundred pages, too long for me to read"
        case .tooMuchText: "\(file.name) has too much text for me to read"
        case .cannotOpen: "I couldn't open \(file.name)"
        case .notFound: "I couldn't find \(file.name) where it was"
        }
    }

    // The voice needs the same internet and the same Deepgram service, so these failures have no line.
    static func failure(_ error: any Error) -> String? {
        switch error {
        case is SpeechError: nil
        case let error as AudioSourceError: audio(error)
        case let error as ScreenError: screen(error)
        case let error as BrainError: brain(error)
        case is DrawingError: couldNotDraw
        case ModelError.cannotShow: couldNotShowModel
        case is ModelError: couldNotMakeModel
        default: somethingWentWrong
        }
    }

    // A typed question's failure is shown in the chat, so it always has a line, even where the voice has none.
    static func chatFailure(_ error: any Error) -> String {
        if let line = failure(error) {
            return line
        }
        switch error {
        case BrainError.noInternet: return noInternet
        default: return somethingWentWrong
        }
    }

    private static func audio(_ error: AudioSourceError) -> String {
        switch error {
        case .microphoneNotAllowed: "Umi can't use the microphone. Allow it in Umi's Settings or System Settings."
        case .microphoneUnavailable: "The microphone didn't start. Check your input device and try again."
        #if DEBUG
        case .audioFileUnreadable: somethingWentWrong
        #endif
        }
    }

    private static func screen(_ error: ScreenError) -> String {
        switch error {
        case .notAllowed: "Umi can't see your screen. Allow Screen Recording in Umi's Settings or System Settings."
        case .needsRelaunch: "Screen Recording is on, but Umi needs a relaunch. Quit Umi and open it again."
        default: "Umi couldn't take a picture of your screen. Please try again."
        }
    }

    private static func brain(_ error: BrainError) -> String? {
        switch error {
        case .notInstalled(.claude): "Claude Code isn't installed. Install it, then sign in with claude auth login."
        case .notInstalled(.codex): "Codex isn't installed. Install it, then sign in with codex login."
        case .notSignedIn(.claude): "Claude Code isn't signed in. Run claude auth login in Terminal."
        case .notSignedIn(.codex): "Codex isn't signed in with ChatGPT. Run codex login in Terminal."
        case .limitReached(.claude): "Your Claude usage limit is reached. Try again after it resets."
        case .limitReached(.codex): "Your Codex usage limit is reached. Try again after it resets."
        case .noInternet: nil
        case .codexCannotUseModel: "Your Codex account can't use GPT-6.2 Astra, so Codex can't answer."
        case .didNotStart(let brain), .failed(let brain), .answerEndedEarly(let brain):
            "\(brain.title) couldn't answer this time. Please try again."
        }
    }
}
