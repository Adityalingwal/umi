import Foundation
import Testing
@testable import Umi

struct MemoryOfferTests {
    @Test func anOfferedNoteIsSavedOnlyByTheUsersYes() async throws {
        let suite = "umi-offer-test-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = MemoryStore(defaults: defaults)
        let offers = MemoryOffers(memory: store, duration: .milliseconds(150))
        offers.canShow = { true }
        let cello = MemoryOffer(kind: .fact, text: "plays a violet cello", replaced: nil, wasAsked: false)
        let brief = MemoryOffer(kind: .rule, text: "keeps answers brief", replaced: nil, wasAsked: false)
        let kettle = MemoryOffer(kind: .fact, text: "keeps a green kettle", replaced: nil, wasAsked: false)

        let changes: [MemoryChange] = [.offer(kind: .fact, text: cello.text, replaces: nil)]
        let applied = store.apply(changes)
        #expect(store.notes.isEmpty)
        #expect(store.card(from: changes, applied: applied) == cello)

        // No.
        offers.show(cello, stamp: offers.stamp()) { _ in }
        offers.refuse()
        // A new turn, and a card asked before it.
        let asked = offers.stamp()
        offers.show(cello, stamp: offers.stamp()) { _ in }
        offers.userMovedOn()
        offers.show(cello, stamp: asked) { _ in }
        #expect(offers.card == nil)
        // A card replaced by another.
        offers.show(cello, stamp: offers.stamp()) { _ in }
        offers.show(kettle, stamp: offers.stamp()) { _ in }
        // No answer in the time.
        try await Task.sleep(for: .milliseconds(500))
        #expect(offers.card == nil)
        #expect(store.notes.isEmpty)
        #expect(store.declined.map(\.text) == [cello.text, kettle.text])

        offers.show(brief, stamp: offers.stamp()) { _ in }
        offers.accept()
        #expect(store.notes.map(\.text) == [brief.text])
    }
}
