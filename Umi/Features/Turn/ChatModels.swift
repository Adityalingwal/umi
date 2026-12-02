import Foundation

// The 3D model builds as one question's answer may use them: a build it starts belongs to the question's chat, and only
// a build of that chat can be stopped from it.
struct ChatModels {
    let builds: ModelBuilds
    let chatID: UUID
    // The builds the question was told about, which are the only ones its answer may stop.
    let told: [ModelBuild]
    let make: (ModelRequest) -> AsyncThrowingStream<String, any Error>

    func start(_ header: ModelHeader, picture: ScreenPicture, usesVoice: Bool) {
        builds.start(header, picture: picture, chatID: chatID, usesVoice: usesVoice, make: make)
    }

    // Umi's line for the stop. A title names exactly one of the builds the question was told about, and that build
    // alone is stopped, only while it still builds. With no title, the build still going in the chat is meant, when
    // there is exactly one.
    func stop(_ ask: ModelStopAsk) -> String {
        let build: ModelBuild
        if let title = ask.title {
            let named = told.filter { $0.title.compare(title, options: .caseInsensitive) == .orderedSame }
            guard !named.isEmpty else { return "No 3D model with that title is being built." }
            guard named.count == 1, let only = named.first else { return Self.whichOne }
            build = only
        } else {
            let running = builds.building(inChat: chatID)
            guard !running.isEmpty else { return "No 3D model is being built, so there's nothing to stop." }
            guard running.count == 1, let only = running.first else { return Self.whichOne }
            build = only
        }
        guard builds.stop(build.id) else { return "That 3D model is no longer being built." }
        return ask.say ?? "I stopped the 3D model."
    }

    private static let whichOne = "More than one 3D model is being built. Tell me which one to stop."
}
