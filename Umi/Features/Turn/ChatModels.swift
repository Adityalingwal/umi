import Foundation

// The 3D model builds as one question's answer may use them: a build it starts belongs to the question's chat, and only
// a build of that chat can be stopped from it.
struct ChatModels {
    let builds: ModelBuilds
    let chatID: UUID
    let make: (ModelRequest) -> AsyncThrowingStream<String, any Error>

    func start(_ header: ModelHeader, picture: ScreenPicture, usesVoice: Bool) {
        builds.start(header, picture: picture, chatID: chatID, usesVoice: usesVoice, make: make)
    }

    // Umi's line for the stop: the brain's own once a build was stopped, else why nothing was.
    func stop(_ ask: ModelStopAsk) -> String {
        if builds.stop(titled: ask.title, inChat: chatID) {
            return ask.say ?? "I stopped the 3D model."
        }
        if builds.building(inChat: chatID).isEmpty {
            return "No 3D model is being built, so there's nothing to stop."
        }
        return "More than one 3D model is being built. Tell me which one to stop."
    }
}
