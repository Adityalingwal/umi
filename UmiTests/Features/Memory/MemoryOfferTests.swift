import Foundation
import Testing
@testable import Umi

struct MemoryOfferTests {
    private let offer = MemoryOffer(kind: .fact, text: "plays a violet cello", replaced: nil, wasAsked: false)

    @Test func anOfferedNoteIsSavedOnlyByTheUsersYes() throws {
        let suite = "umi-offer-test-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = MemoryStore(defaults: defaults)
        let offers = MemoryOffers(memory: store)
        offers.canShow = { true }

        let applied = store.apply([.offer(kind: .fact, text: offer.text, replaces: nil)])
        #expect(store.notes.isEmpty)
        #expect(applied.askedReplace == nil)
        let changes: [MemoryChange] = [.offer(kind: .fact, text: offer.text, replaces: nil)]
        let card = try #require(store.card(from: changes, applied: applied))

        offers.show(card, stamp: offers.stamp()) { _ in }
        offers.refuse()
        #expect(store.notes.isEmpty)
        #expect(store.declined.count == 1)

        offers.show(offer, stamp: offers.stamp()) { _ in }
        offers.userMovedOn()
        offers.show(offer, stamp: offers.stamp()) { _ in }
        let another = MemoryOffer(kind: .rule, text: "keeps answers brief", replaced: nil, wasAsked: false)
        offers.show(another, stamp: offers.stamp()) { _ in }
        #expect(store.notes.isEmpty)

        offers.accept()
        #expect(store.notes.map(\.text) == ["keeps answers brief"])
        #expect(store.declined.map(\.text) == ["plays a violet cello"])
    }

    @Test func aCardAskedBeforeANewTurnNeverShowsAndSavesNothing() throws {
        let suite = "umi-offer-test-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = MemoryStore(defaults: defaults)
        let offers = MemoryOffers(memory: store)
        offers.canShow = { true }
        let asked = offers.stamp()
        offers.userMovedOn()

        offers.show(offer, stamp: asked) { _ in }
        #expect(offers.card == nil)
        #expect(store.notes.isEmpty)
        #expect(store.declined.isEmpty)
    }
}
