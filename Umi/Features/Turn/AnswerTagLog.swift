import OSLog

// What the answer's tag readers took out of the answer, in counts only.
enum AnswerTagLog {
    private static let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Umi", category: "Turn")

    static func sources(_ tags: SourceTagReader) {
        let named = tags.tagCount
        let shown = tags.sources.count
        let dropped = tags.droppedCount
        guard named > 0 || dropped > 0 else { return }
        logger.notice("The answer named \(named, privacy: .public) sources; \(shown, privacy: .public) show as chips")
        if dropped > 0 {
            logger.notice("Source tags dropped as never closed: \(dropped, privacy: .public)")
        }
    }

    static func nextSteps(_ tags: NextStepTagReader) {
        let count = tags.tagCount
        if count > 0 {
            logger.notice("Next-step tags taken out of the answer: \(count, privacy: .public)")
        }
        if tags.hasUnfinishedTag {
            logger.notice("A next-step tag was never closed; it was taken out and gives no question")
        }
    }

    static func newChat(_ tags: NewChatTagReader) {
        let count = tags.tagCount
        if count > 0 {
            logger.notice("New-chat tags taken out of the answer: \(count, privacy: .public)")
        }
        if tags.hasUnfinishedTag {
            logger.notice("A new-chat tag was never closed; it was taken out and asks for nothing")
        }
        if tags.isNoteTooLong {
            logger.notice("The new chat's note was too long to be a note, so the new chat starts empty")
        }
    }

    static func memory(_ tags: MemoryTagReader) {
        let rememberCount = tags.tagCount - tags.forgetCount - tags.offerCount
        if rememberCount > 0 {
            logger.notice("Remember tags taken out of the answer: \(rememberCount, privacy: .public)")
        }
        if tags.forgetCount > 0 {
            logger.notice("Forget tags taken out of the answer: \(tags.forgetCount, privacy: .public)")
        }
        if tags.offerCount > 0 {
            logger.notice("Offer tags taken out of the answer: \(tags.offerCount, privacy: .public)")
        }
        if tags.extraOfferCount > 0 {
            logger.notice("Offer tags after the first, dropped: \(tags.extraOfferCount, privacy: .public)")
        }
        if tags.droppedCount > 0 {
            logger.notice("Memory tags that asked for nothing: \(tags.droppedCount, privacy: .public)")
        }
        if tags.hasUnfinishedTag {
            logger.notice("A memory tag was never closed; it was taken out and asks for nothing")
        }
    }

    static func jobProblems(_ problems: [JobTagReader.Problem]) {
        problems.forEach { logger.notice("A job tag was dropped: \(String(describing: $0), privacy: .public)") }
    }
}
