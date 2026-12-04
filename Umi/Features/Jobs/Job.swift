import Foundation

nonisolated struct Job: Identifiable, Equatable, Sendable {
    enum State: Equatable, Sendable {
        case working
        // The job's own Claude could not reach the internet. It carries on by itself when the Mac's network status
        // says the internet is back, and still counts as the one running job.
        case waitingForInternet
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
    // Umi has already carried this job on once by itself after a failure; only the user's words or "Try again" give
    // the allowance back, so Umi's own carry-ons can never loop.
    var hasUsedRetry = false

    var isWorking: Bool {
        state == .working
    }

    // Working, or waiting for the internet or for Umi's retry: the one job that runs.
    var isRunning: Bool {
        state == .working || state == .waitingForInternet
    }

    // A job that did not finish, in any way, and keeps a conversation to carry on from.
    var canTryAgain: Bool {
        guard keepsConversation, case .failed = state else { return false }
        return true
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

    // The same job works again: its card, name and row stay, its new result and files join it. The user's own doing
    // (words, "Try again") makes it a job of this launch, told to the brain in full, starts its checklist again for
    // words and gives back Umi's one retry; Umi's own carry-ons change none of that, so a saved job stays at outline.
    mutating func carryOn(because reason: JobCarryOn) {
        state = .working
        endedAt = nil
        guard reason.isUsers else { return }
        isOfThisLaunch = true
        hasUsedRetry = false
        if case .words(let words) = reason {
            steps = []
            messages.append(words)
        }
    }

    // Every step is done and the job has not ended yet.
    var isFinalizing: Bool {
        isWorking && !steps.isEmpty && currentStepIndex == nil
    }
}
