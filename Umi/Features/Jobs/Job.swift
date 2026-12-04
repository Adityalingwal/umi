import Foundation

nonisolated struct Job: Identifiable, Equatable, Sendable {
    enum State: Equatable, Sendable {
        case working
        case done(result: String)
        case failed(JobFailure)
        case stopped
    }

    let id: UUID
    let name: String
    let task: String
    let startedAt: Date
    // The chat the job was started from; a job made before there were many chats belongs to none.
    var chatID: UUID?
    var endedAt: Date?
    var steps: [JobStep] = []
    var messages: [String] = []
    var state = State.working
    var files: [JobFile] = []
    // The copies of the user's files the job was given, so they are not counted among the files it made.
    var copiedFileNames: [String] = []
    // Made from #184 on, its conversation is kept, so it can be woken; an older job has none and works as it did.
    var keepsConversation = false
    // Started or woken since Umi opened, so the brain may be told all of it; a saved job is told only by its outline.
    var isOfThisLaunch = false

    var isWorking: Bool {
        state == .working
    }

    var madeFiles: [JobFile] {
        files.filter { !copiedFileNames.contains($0.name) }
    }

    var doneCount: Int {
        steps.count { $0.isDone }
    }

    var currentStepIndex: Int? {
        steps.firstIndex { !$0.isDone }
    }

    mutating func end(as state: State) {
        self.state = state
        endedAt = .now
    }

    // The same job works again: its card, name and row stay, its new result and files join it.
    mutating func wake(saying words: String) {
        state = .working
        endedAt = nil
        isOfThisLaunch = true
        steps = []
        messages.append(words)
    }

    // Every step is done and the job has not ended yet.
    var isFinalizing: Bool {
        isWorking && !steps.isEmpty && currentStepIndex == nil
    }
}
