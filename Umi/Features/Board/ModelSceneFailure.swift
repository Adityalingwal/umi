nonisolated enum ModelSceneFailure: Error {
    case libraryMissing
    case didNotLoad
    case timedOut
    case brokeBeforeFirstStep
    case noSteps
    case unreadableSteps
}
