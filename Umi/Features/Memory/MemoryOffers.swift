import Foundation
import Observation

// The one card that asks the user whether to keep a note, from its showing to its end. It shows once the turn is over
// and closes by itself after five seconds; a new turn, a new card, Esc, No or no answer end it without a Yes. A Yes
// saves through the memory, with the same rules as a save at that moment. An offer of Umi's own that ends without a Yes
// is kept as declined; a replace the user asked for is not, and its answer gets "Memory is full" instead.
@Observable
final class MemoryOffers {
    struct Card: Equatable, Identifiable {
        let id = UUID()
        let offer: MemoryOffer
    }

    // What an answer's memory changes and its card are made against: the memory's version when its question was
    // asked (nil when memory was off), and the count of turns then. Each removal, edit, "Clear all" and switch changes
    // the version; each hold, typed question, typing key and Esc changes the count.
    struct Stamp {
        let version: Int?
        let turnStarts: Int
    }

    private(set) var card: Card?
    @ObservationIgnored private var turnStarts = 0
    // Set by whatever puts the card on screen; false while nothing can, so a card is then dropped before it shows.
    @ObservationIgnored var canShow: () -> Bool = { false }
    @ObservationIgnored private var memoryVersion = 0
    @ObservationIgnored private var keep: ([String]) -> Void = { _ in }
    @ObservationIgnored private var closing: Task<Void, Never>?
    @ObservationIgnored private let memory: MemoryStore
    @ObservationIgnored private let duration: Duration
    @ObservationIgnored private let log = MemoryLog()

    // The card closes by itself after five seconds; a test may ask for less.
    init(memory: MemoryStore, duration: Duration = .seconds(5)) {
        self.memory = memory
        self.duration = duration
        memory.onVersionChange = { [weak self] in self?.memoryChanged() }
    }

    func stamp() -> Stamp {
        Stamp(version: memory.isOn ? memory.version : nil, turnStarts: turnStarts)
    }

    // `keep` puts lines under the answer that offered the note. A card whose turn was replaced, or whose memory changed
    // since its question was asked, is dropped and not kept as declined.
    func show(_ offer: MemoryOffer, stamp asked: Stamp, keep: @escaping ([String]) -> Void) {
        guard let version = asked.version, asked.turnStarts == turnStarts, memory.isOn, memory.version == version,
              canShow() else {
            log.cardNotShown(asked: offer.wasAsked)
            if offer.wasAsked {
                keep([MemoryStore.fullLine])
            }
            return
        }
        end(because: "a newer card replaced it")
        self.keep = keep
        memoryVersion = version
        card = Card(offer: offer)
        log.cardShown(offer)
        closing = Task { [weak self, duration] in
            try? await Task.sleep(for: duration)
            guard !Task.isCancelled else { return }
            self?.end(because: "no answer in five seconds")
        }
    }

    func accept() {
        guard let shown = card else { return }
        close()
        log.cardEnded("Yes")
        guard memory.isOn, memory.version == memoryVersion else {
            log.yesSavedNothing()
            return
        }
        keep(memory.accept(shown.offer))
    }

    func refuse() {
        end(because: "No")
    }

    // A hold, a typed question, the typing key and Esc: the card closes at once, as no answer.
    func userMovedOn() {
        turnStarts += 1
        end(because: "a new turn started")
    }

    // Memory switched off, cleared or changed while the card shows: it closes at once and is not kept as declined.
    private func memoryChanged() {
        guard card != nil else { return }
        close()
        log.cardEnded("memory changed")
    }

    private func end(because reason: StaticString) {
        guard let shown = card else { return }
        close()
        log.cardEnded(reason)
        guard !shown.offer.wasAsked else {
            keep([MemoryStore.fullLine])
            return
        }
        guard memory.isOn, memory.version == memoryVersion else {
            log.notKeptAsDeclined("memory changed or was off since the card showed")
            return
        }
        memory.decline(shown.offer)
    }

    private func close() {
        closing?.cancel()
        closing = nil
        card = nil
    }
}
