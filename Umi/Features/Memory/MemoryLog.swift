import OSLog

// What the log says about the memory: counts, ids and sizes, never a note's words.
struct MemoryLog {
    private let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Umi", category: "Memory")

    func switched(isOn: Bool) {
        logger.notice("Memory is now \(isOn ? "on" : "off", privacy: .public)")
    }

    func loaded(_ notes: [MemoryNote], declined: Int) {
        let used = notes.reduce(0) { $0 + $1.text.count }
        logger.notice("""
            Memory holds \(notes.count, privacy: .public) notes: \(used, privacy: .public) characters, \
            and \(declined, privacy: .public) declined offers
            """)
    }

    func keptForThisRun() {
        logger.notice("Memory is kept for this run only: the database is not open")
    }

    func failed(_ what: StaticString, error: any Error) {
        let error = error as NSError
        logger.error("\(what, privacy: .public): \(error.domain, privacy: .public) \(error.code, privacy: .public)")
    }

    func carried(by what: String, notes: [MemoryNote], declined: Int = 0, isOn: Bool) {
        guard isOn else {
            logger.notice("\(what, privacy: .public) carry no memory: it is off")
            return
        }
        let ids = notes.map { String($0.id) }.joined(separator: ",")
        let used = notes.reduce(0) { $0 + $1.text.count }
        let count = notes.count
        let limit = MemoryLimit.characters
        logger.notice("""
            \(what, privacy: .public) carry memory: \(count, privacy: .public) notes (ids \(ids, privacy: .public)), \
            \(used, privacy: .public) of \(limit, privacy: .public) characters, \
            \(declined, privacy: .public) declined offers
            """)
    }

    func saved(_ note: MemoryNote) {
        let size = note.text.count
        logger.notice("A note was saved: id \(note.id, privacy: .public), \(size, privacy: .public) characters")
    }

    func replaced(_ note: MemoryNote) {
        let size = note.text.count
        logger.notice("A note was replaced: id \(note.id, privacy: .public), \(size, privacy: .public) characters")
    }

    func unchanged(_ reason: StaticString) {
        logger.notice("A memory change was dropped: \(reason, privacy: .public)")
    }

    func noRoom(for characters: Int, free: Int) {
        logger.notice("A note does not fit: \(characters, privacy: .public) characters, \(free, privacy: .public) free")
    }

    func edited(_ id: Int, kept: Bool) {
        let outcome = kept ? "kept" : "not kept: it passes the limit"
        logger.notice("An edit of id \(id, privacy: .public) was \(outcome, privacy: .public)")
    }

    func deleted(_ id: Int) {
        logger.notice("A note was deleted: id \(id, privacy: .public)")
    }

    func forgetMissed(_ id: Int) {
        logger.notice("A forget named id \(id, privacy: .public), which is not there: nothing removed")
    }

    func cleared(_ count: Int, declined: Int) {
        logger.notice("""
            Clear all removed \(count, privacy: .public) notes and \(declined, privacy: .public) declined offers
            """)
    }

    func offerDropped(_ reason: StaticString) {
        logger.notice("An offer was dropped: \(reason, privacy: .public)")
    }

    func cardShown(_ offer: MemoryOffer) {
        let size = offer.text.count
        let asked = offer.wasAsked ? "a replace the user asked for" : "an offer"
        let replaced = offer.replaced.map { String($0.id) } ?? "none"
        logger.notice("""
            A card shows \(asked, privacy: .public): \(offer.kind.rawValue, privacy: .public), \
            \(size, privacy: .public) characters, replaces id \(replaced, privacy: .public)
            """)
    }

    func cardNotShown(asked: Bool) {
        logger.notice("""
            A card was dropped before it showed, so it is not kept as declined (asked: \(asked, privacy: .public))
            """)
    }

    func cardEnded(_ how: StaticString) {
        logger.notice("The card ended: \(how, privacy: .public)")
    }

    func yesSavedNothing() {
        logger.notice("Yes saved nothing: memory changed or was off since the card showed")
    }

    func notKeptAsDeclined(_ reason: StaticString) {
        logger.notice("The card's offer is not kept as declined: \(reason, privacy: .public)")
    }

    func declined(_ offer: DeclinedOffer) {
        let size = offer.text.count
        logger.notice("An offer was declined: id \(offer.id, privacy: .public), \(size, privacy: .public) characters")
    }

    func declinedDeleted(_ id: Int) {
        logger.notice("A declined offer was deleted: id \(id, privacy: .public)")
    }

    func declinedLeft(_ id: Int) {
        logger.notice("A declined offer was removed, as the user saved the same note: id \(id, privacy: .public)")
    }
}
