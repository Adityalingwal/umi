import Foundation

// One 3D model being built in the background, as its card in the chat shows it. It lives in this run only.
struct ModelBuild: Identifiable, Equatable {
    enum State: Equatable {
        case building
        case ready
        case stopped
        case didNotFinish
    }

    let id = UUID()
    let title: String
    // The question that asked for it: its chat is where its card shows and its "Drew" line goes, and its answer is the
    // one the model is kept with.
    let question: QuestionPlace
    // The language Umi's own lines about it are said in, taken from the words the brain wrote for it.
    let language: JobLanguage
    // Whether the question it was asked in was answered with a voice, so its lines are spoken in the same way.
    let usesVoice: Bool
    var state = State.building

    var chatID: UUID {
        question.chatID
    }

    var isBuilding: Bool {
        state == .building
    }
}
