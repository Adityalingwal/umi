import AppKit
import Testing
@testable import Umi

struct TalkHoldTests {
    // Nothing starts until the talk key has been down alone for the settle time, so Option+arrow and Option+letter
    // never open the microphone or take a screen picture.
    @Test func leftOptionWithAnotherKeyStartsNoTalkButHeldAloneDoes() {
        let key = TalkKey.leftOption
        let down = NSEvent.ModifierFlags(rawValue: key.deviceBit | NSEvent.ModifierFlags.option.rawValue)
        let settled = 10 + TalkHold.settleTime

        var typed = TalkHold(key: key)
        #expect(typed.modifiersChanged(keyCode: key.keyCode, flags: down, at: 10) == nil)
        #expect(typed.anotherInput() == nil)
        #expect(typed.settled(at: settled + 1) == nil)

        var held = TalkHold(key: key)
        #expect(held.modifiersChanged(keyCode: key.keyCode, flags: down, at: 10) == nil)
        #expect(held.settled(at: settled - 0.01) == nil)
        #expect(held.settled(at: settled) == .began)
    }
}
