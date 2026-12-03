import Foundation
import Observation

// Umi's one memory: the notes, the on/off switch and the size limit. The notes are read from the database file once and
// kept here; each change is written after the writes before it.
@Observable
final class MemoryStore {
    private static let switchKey = "memoryIsOn"

    private(set) var notes: [MemoryNote] = []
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
        for change in changes {
            switch apply(change) {
            case .remembered(let line): lines.append(line)
            case .full: isFull = true
            case .unchanged: break
            }
        }
        return lines + (isFull ? ["Memory is full"] : [])
    }

    private enum Outcome {
        case remembered(String)
        case full
        case unchanged
    }

    private func apply(_ change: MemoryChange) -> Outcome {
        switch change {
        case let .save(kind, text):
            return save(MemoryNote.clean(text), kind: kind)
        case let .replace(id, kind, text):
            return replace(id, with: MemoryNote.clean(text), kind: kind)
        }
    }

    // A note is full when it does not fit in the free room, judged before any old note goes.
    private func save(_ words: String, kind: MemoryKind) -> Outcome {
        guard !words.isEmpty, !notes.contains(where: { $0.text == words }) else {
            log.unchanged("a repeat or empty note")
            return .unchanged
        }
        guard words.count <= freeCharacters else {
            log.noRoom(for: words.count, free: freeCharacters)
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
        guard let index = notes.firstIndex(where: { $0.id == id }) else {
            log.unchanged("a replace of an id that is not there")
            return .unchanged
        }
        guard !words.isEmpty, !notes.contains(where: { $0.text == words }) else {
            log.unchanged("a repeat or empty replace")
            return .unchanged
        }
        guard words.count <= freeCharacters else {
            log.noRoom(for: words.count, free: freeCharacters)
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
        notes.removeAll { $0.id == id }
        version += 1
        afterEarlierWrites { database in try await database.delete(id) }
        log.deleted(id)
    }

    func clearAll() {
        let count = notes.count
        notes.removeAll()
        version += 1
        afterEarlierWrites { database in try await database.deleteAll() }
        log.cleared(count)
    }

    func saved() async {
        await saving?.value
    }

    private func write(_ note: MemoryNote) {
        afterEarlierWrites { database in try await database.write(note) }
    }

    private func afterEarlierWrites(_ work: @escaping (MemoryDatabase) async throws -> Void) {
        guard let database else { return }
        let previous = saving
        saving = Task { [log] in
            await previous?.value
            do {
                try await work(database)
            } catch {
                log.failed("Memory could not be saved", error: error)
            }
        }
    }
}
