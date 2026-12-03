import Foundation
import Observation

// Umi's one memory: the notes, the on/off switch and the size limit. The notes are read from the database file once and
// kept here; each change is written after the writes before it.
@Observable
final class MemoryStore {
    private static let switchKey = "memoryIsOn"

    private(set) var notes: [MemoryNote] = []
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
    @ObservationIgnored private(set) var version = 0
    @ObservationIgnored private var lastID = 0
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
            lastID = notes.map(\.id).max() ?? 0
            log.loaded(notes)
        } catch {
            log.failed("Memory could not be read", error: error)
        }
    }

    // What a question carries: the memory, or the line that it is off. Built from the notes now.
    func questionText() -> String {
        log.carried(by: "The question's instructions", notes: notes, isOn: isOn)
        return isOn ? MemoryBlock.text(of: notes) : MemoryBlock.off
    }

    // What a job's instructions carry when it starts: nothing while memory is off or empty.
    func jobText() -> String? {
        log.carried(by: "The job's instructions", notes: notes, isOn: isOn)
        return isOn && !notes.isEmpty ? MemoryBlock.text(of: notes) : nil
    }

    // The lines the chat shows under the answer, once it has ended as it should.
    func apply(_ changes: [MemoryChange]) -> [String] {
        var lines: [String] = []
        var isFull = false
        forgottenInThisAnswer = []
        defer { forgottenInThisAnswer = [] }
        for change in changes {
            switch apply(change) {
            case .remembered(let line): lines.append(line)
            case .full: isFull = true
            case .unchanged, .forgotten: break
            }
        }
        return lines + (isFull ? ["Memory is full"] : [])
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
        case forgotten
        case unchanged
    }

    private func apply(_ change: MemoryChange) -> Outcome {
        switch change {
        case let .save(kind, text):
            return save(MemoryNote.clean(text), kind: kind)
        case let .replace(id, kind, text):
            return replace(id, with: MemoryNote.clean(text), kind: kind)
        case let .forget(id):
            return forget(id)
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
        return .remembered("Remembered: " + words)
    }

    private func replace(_ id: Int, with words: String, kind: MemoryKind) -> Outcome {
        guard !forgottenInThisAnswer.contains(id), let index = notes.firstIndex(where: { $0.id == id }) else {
            log.unchanged("a replace of an id that is not there")
            return .unchanged
        }
        guard !words.isEmpty, !liveNotes.contains(where: { $0.text == words }) else {
            log.unchanged("a repeat or empty replace")
            return .unchanged
        }
        guard words.count <= liveFreeCharacters else {
            log.noRoom(for: words.count, free: liveFreeCharacters)
            return .full
        }
        notes[index] = MemoryNote(id: id, text: words, kind: kind, savedAt: .now)
        write(notes[index])
        log.replaced(notes[index])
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
            self?.log.cleared(self?.notes.count ?? 0)
            self?.notes.removeAll()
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
