import Foundation
import Observation

// Umi's one memory: the notes, the on/off switch and the size limit. The notes are read from the database file once and
// kept here; each change is written after the writes before it.
@Observable
final class MemoryStore {
    private static let switchKey = "memoryIsOn"
    static let fullLine = "Memory is full"

    private(set) var notes: [MemoryNote] = []
    // The offers the user did not keep: not notes, and not counted in the size limit.
    private(set) var declined: [DeclinedOffer] = []
    // Set when a removal could not be written; the note then stays, so what the page shows is what the file holds.
    private(set) var problem: String?
    var isOn: Bool {
        didSet {
            guard isOn != oldValue else { return }
            defaults.set(isOn, forKey: Self.switchKey)
            version += 1
            log.switched(isOn: isOn)
        }
    }

    // Each removal, edit, "Clear all" and switch counts, so an answer that was asked before one drops its changes.
    @ObservationIgnored private(set) var version = 0 {
        didSet { onVersionChange() }
    }
    // Told at each change of the version, so a card that asks about the memory as it was can close.
    @ObservationIgnored var onVersionChange: () -> Void = {}
    @ObservationIgnored private var lastID = 0
    @ObservationIgnored private var lastDeclinedID = 0
    @ObservationIgnored private var database: MemoryDatabase?
    @ObservationIgnored private var saving: Task<Void, Never>?
    // The ids an answer being applied has forgotten: later tags of that answer see the notes without them.
    @ObservationIgnored private var forgottenInThisAnswer: Set<Int> = []
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let log = MemoryLog()

    init(defaults: UserDefaults) {
        self.defaults = defaults
        isOn = defaults.object(forKey: Self.switchKey) as? Bool ?? true
    }

    var usedCharacters: Int {
        notes.reduce(0) { $0 + $1.text.count }
    }

    var freeCharacters: Int {
        MemoryLimit.characters - usedCharacters
    }

    // Read once, before any question is taken. With no database the notes live for this run.
    func load(from database: MemoryDatabase?) async {
        self.database = database
        guard let database else {
            log.keptForThisRun()
            return
        }
        do {
            notes = try await database.notes()
            declined = try await database.declined()
            lastID = notes.map(\.id).max() ?? 0
            lastDeclinedID = declined.map(\.id).max() ?? 0
            log.loaded(notes, declined: declined.count)
        } catch {
            log.failed("Memory could not be read", error: error)
        }
    }

    // What a question carries: the memory and the declined offers, or the line that it is off. Built from them now.
    func questionText() -> String {
        log.carried(by: "The question's instructions", notes: notes, declined: declined.count, isOn: isOn)
        return isOn ? MemoryBlock.text(of: notes, declined: declined) : MemoryBlock.off
    }

    // What a job's instructions carry when it starts: nothing while memory is off or empty.
    func jobText() -> String? {
        log.carried(by: "The job's instructions", notes: notes, isOn: isOn)
        return isOn && !notes.isEmpty ? MemoryBlock.text(of: notes) : nil
    }

    // What an answer's changes did, once it has ended as it should: the lines the chat shows under it, and the one
    // replace the user asked for that fits only once the old note is gone, which waits for the user's Yes.
    struct Applied {
        var lines: [String] = []
        var askedReplace: MemoryOffer?
    }

    func apply(_ changes: [MemoryChange]) -> Applied {
        var applied = Applied()
        var isFull = false
        forgottenInThisAnswer = []
        defer { forgottenInThisAnswer = [] }
        for change in changes {
            switch apply(change, hasCard: applied.askedReplace != nil) {
            case .remembered(let line): applied.lines.append(line)
            case .full: isFull = true
            case .card(let offer): applied.askedReplace = offer
            case .unchanged, .forgotten: break
            }
        }
        if isFull {
            applied.lines.append(Self.fullLine)
        }
        return applied
    }

    private var liveNotes: [MemoryNote] {
        notes.filter { !forgottenInThisAnswer.contains($0.id) }
    }

    private var liveFreeCharacters: Int {
        MemoryLimit.characters - liveNotes.reduce(0) { $0 + $1.text.count }
    }

    private enum Outcome {
        case remembered(String)
        case full
        case card(MemoryOffer)
        case forgotten
        case unchanged
    }

    private func apply(_ change: MemoryChange, hasCard: Bool) -> Outcome {
        switch change {
        case let .save(kind, text):
            return save(MemoryNote.clean(text), kind: kind)
        case let .replace(id, kind, text):
            return replace(id, with: MemoryNote.clean(text), kind: kind, mayAsk: !hasCard)
        case let .forget(id):
            return forget(id)
        case .offer:
            return .unchanged
        }
    }

    // A removal by voice: no line in the chat, the answer said so and the Memory page shows it.
    private func forget(_ id: Int) -> Outcome {
        guard liveNotes.contains(where: { $0.id == id }) else {
            log.forgetMissed(id)
            return .unchanged
        }
        forgottenInThisAnswer.insert(id)
        delete(id)
        return .forgotten
    }

    // A note is full when it does not fit in the free room, judged before any old note goes.
    private func save(_ words: String, kind: MemoryKind) -> Outcome {
        guard !words.isEmpty, !liveNotes.contains(where: { $0.text == words }) else {
            log.unchanged("a repeat or empty note")
            return .unchanged
        }
        guard words.count <= liveFreeCharacters else {
            log.noRoom(for: words.count, free: liveFreeCharacters)
            return .full
        }
        lastID += 1
        let note = MemoryNote(id: lastID, text: words, kind: kind, savedAt: .now)
        notes.append(note)
        write(note)
        log.saved(note)
        dropDeclined(matching: words)
        return .remembered("Remembered: " + words)
    }

    // With `mayAsk`, a replace that fits only once the old note is gone becomes a card for the user's Yes; with
    // `givesUpOld`, the old note's room counts, as it does on that Yes.
    private func replace(
        _ id: Int,
        with words: String,
        kind: MemoryKind,
        mayAsk: Bool = false,
        givesUpOld: Bool = false
    ) -> Outcome {
        guard !forgottenInThisAnswer.contains(id), let index = notes.firstIndex(where: { $0.id == id }) else {
            log.unchanged("a replace of an id that is not there")
            return .unchanged
        }
        guard !words.isEmpty, !liveNotes.contains(where: { $0.text == words }) else {
            log.unchanged("a repeat or empty replace")
            return .unchanged
        }
        let old = notes[index].text.count
        let free = liveFreeCharacters + (givesUpOld ? old : 0)
        guard words.count <= free else {
            if mayAsk, words.count <= free + old {
                let replaced = MemoryOffer.Replaced(id: id, text: MemoryNote.clean(notes[index].text))
                return .card(MemoryOffer(kind: kind, text: words, replaced: replaced, wasAsked: true))
            }
            log.noRoom(for: words.count, free: free)
            return .full
        }
        notes[index] = MemoryNote(id: id, text: words, kind: kind, savedAt: .now)
        write(notes[index])
        log.replaced(notes[index])
        dropDeclined(matching: words)
        return .remembered("Remembered: " + words)
    }

    enum Edit {
        case kept
        case unchanged
        case empty
        case tooLong
    }

    // A note edited on the Memory page; one that would pass the limit is not kept.
    func edit(_ id: Int, to text: String) -> Edit {
        let words = MemoryNote.clean(text)
        guard let index = notes.firstIndex(where: { $0.id == id }), words != notes[index].text else {
            return .unchanged
        }
        guard !words.isEmpty else { return .empty }
        guard usedCharacters - notes[index].text.count + words.count <= MemoryLimit.characters else {
            log.edited(id, kept: false)
            return .tooLong
        }
        notes[index].text = words
        version += 1
        write(notes[index])
        log.edited(id, kept: true)
        return .kept
    }

    func delete(_ id: Int) {
        guard notes.contains(where: { $0.id == id }) else { return }
        version += 1
        afterEarlierWrites({ database in try await database.delete(id) }, onSuccess: { [weak self] in
            self?.notes.removeAll { $0.id == id }
            self?.log.deleted(id)
        })
    }

    func clearAll() {
        version += 1
        afterEarlierWrites({ database in try await database.deleteAll() }, onSuccess: { [weak self] in
            self?.log.cleared(self?.notes.count ?? 0, declined: self?.declined.count ?? 0)
            self?.notes.removeAll()
            self?.declined.removeAll()
        })
    }

    func saved() async {
        await saving?.value
    }

    private func write(_ note: MemoryNote) {
        afterEarlierWrites { database in try await database.write(note) }
    }

    // A removal takes effect on the page only once the file has it, so a note that is shown is a note that is kept.
    private func afterEarlierWrites(
        _ work: @escaping (MemoryDatabase) async throws -> Void,
        onSuccess: @escaping () -> Void = {}
    ) {
        guard let database else {
            onSuccess()
            return
        }
        let previous = saving
        saving = Task { [weak self, log] in
            await previous?.value
            do {
                try await work(database)
                self?.problem = nil
                onSuccess()
            } catch {
                log.failed("Memory could not be saved", error: error)
                self?.problem = "The change could not be saved. Try again."
            }
        }
    }
}

// In its own extension, so the class's body stays within SwiftLint's length limit.
extension MemoryStore {
    // The one card an answer's changes lead to, judged against the notes as they are after those changes: the replace
    // the user asked for if there is one (an offer beside it is dropped), else the answer's first offer, unless it
    // repeats a note or a declined offer, names a note that is not there, or is a new note that would not fit.
    func card(from changes: [MemoryChange], applied: Applied) -> MemoryOffer? {
        let offer = changes.first { $0.isOffer }
        if let asked = applied.askedReplace {
            if offer != nil {
                log.offerDropped("a replace the user asked for shows its card instead")
            }
            return asked
        }
        guard case let .offer(kind, text, replaces)? = offer else { return nil }
        let words = MemoryNote.clean(text)
        guard isOn, !words.isEmpty else {
            log.offerDropped("memory is off or the offer is empty")
            return nil
        }
        guard !notes.contains(where: { $0.text == words }), !declined.contains(where: { $0.text == words }) else {
            log.offerDropped("a note or a declined offer already says it")
            return nil
        }
        if let replaces {
            guard let old = notes.first(where: { $0.id == replaces }) else {
                log.offerDropped("it replaces a note that is not there")
                return nil
            }
            let replaced = MemoryOffer.Replaced(id: old.id, text: MemoryNote.clean(old.text))
            return MemoryOffer(kind: kind, text: words, replaced: replaced, wasAsked: false)
        }
        guard words.count <= freeCharacters else {
            log.offerDropped("a new note would not fit")
            return nil
        }
        return MemoryOffer(kind: kind, text: words, replaced: nil, wasAsked: false)
    }

    // The user's Yes: the same rules as a save at this moment. The lines go under the answer that offered it.
    func accept(_ offer: MemoryOffer) -> [String] {
        forgottenInThisAnswer = []
        let outcome = offer.replaced.map {
            replace($0.id, with: offer.text, kind: offer.kind, givesUpOld: true)
        } ?? save(offer.text, kind: offer.kind)
        switch outcome {
        case .remembered(let line): return [line]
        case .full: return [Self.fullLine]
        case .card, .forgotten, .unchanged: return []
        }
    }

    // No, or no answer: the offer is not offered again.
    func decline(_ offer: MemoryOffer) {
        guard !declined.contains(where: { $0.text == offer.text }) else { return }
        lastDeclinedID += 1
        let entry = DeclinedOffer(id: lastDeclinedID, text: offer.text, kind: offer.kind, declinedAt: .now)
        declined.append(entry)
        afterEarlierWrites { database in try await database.write(entry) }
        log.declined(entry)
    }

    func deleteDeclined(_ id: Int) {
        guard declined.contains(where: { $0.id == id }) else { return }
        version += 1
        afterEarlierWrites({ database in try await database.deleteDeclined(id) }, onSuccess: { [weak self] in
            self?.declined.removeAll { $0.id == id }
            self?.log.declinedDeleted(id)
        })
    }

    // A note saved with the same words is wanted after all, so it is no longer "not kept".
    private func dropDeclined(matching words: String) {
        guard let entry = declined.first(where: { $0.text == words }) else { return }
        declined.removeAll { $0.text == words }
        afterEarlierWrites { database in try await database.deleteDeclined(withText: words) }
        log.declinedLeft(entry.id)
    }
}
