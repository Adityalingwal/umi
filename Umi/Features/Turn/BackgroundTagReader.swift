// The tags that act on what runs in the background: the job's three and the model-stop tag. The text goes through the
// job tags first, then the model-stop tag, and what is left is the answer's text.
nonisolated struct BackgroundTagReader {
    private var jobs = JobTagReader()
    private var modelStops = ModelStopTagReader()

    var jobAsk: JobAsk? {
        jobs.ask
    }

    var jobProblems: [JobTagReader.Problem] {
        jobs.problems
    }

    var modelStop: ModelStopAsk? {
        modelStops.ask
    }

    // Whether the answer asked for something here, or tried to and failed, so a new chat beside it does not act.
    var asksAnything: Bool {
        jobs.ask != nil || !jobs.problems.isEmpty || modelStops.tagCount > 0
    }

    mutating func add(_ piece: String) -> String {
        modelStops.add(jobs.add(piece))
    }

    mutating func finish() -> String {
        modelStops.add(jobs.finish()) + modelStops.finish()
    }
}
