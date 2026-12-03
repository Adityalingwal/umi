import AppKit

struct TalkHold {
    // Long enough that a typed shortcut such as Option+arrow lands inside it, short enough that the first word is kept.
    static let settleTime: TimeInterval = 0.15

    private enum Phase {
        case released
        case settling(since: TimeInterval)
        case asking
        case waitingForRelease
    }

    private static let modifiers: NSEvent.ModifierFlags = [.command, .control, .option, .shift, .function]

    let key: TalkKey
    private var phase = Phase.released

    var isKeyDown: Bool {
        if case .released = phase { return false }
        return true
    }

    var isSettling: Bool {
        if case .settling = phase { return true }
        return false
    }

    init(key: TalkKey) {
        self.key = key
    }

    mutating func modifiersChanged(keyCode: UInt16, flags: NSEvent.ModifierFlags, at time: TimeInterval) -> HoldEvent? {
        guard keyCode == key.keyCode else {
            return anotherInput()
        }
        let isDown = flags.rawValue & key.deviceBit != 0
        switch (phase, isDown) {
        case (.released, true):
            guard !isOtherModifierHeld(in: flags) else {
                phase = .waitingForRelease
                return nil
            }
            phase = .settling(since: time)
            return nil
        case (.settling, false):
            phase = .released
            return nil
        case (.asking, false):
            phase = .released
            return .ended
        case (.waitingForRelease, false):
            phase = .released
            return nil
        case (.settling, true), (.asking, true), (.waitingForRelease, true), (.released, false):
            return nil
        }
    }

    // True only once the key has been down alone for the settle time; nothing starts before that.
    mutating func settled(at time: TimeInterval) -> HoldEvent? {
        guard case .settling(let since) = phase, time - since >= Self.settleTime else { return nil }
        phase = .asking
        return .began
    }

    // Any key or click while the talk key is down: before the settle time nothing started, after it the hold cancels.
    mutating func anotherInput() -> HoldEvent? {
        switch phase {
        case .settling:
            phase = .waitingForRelease
            return nil
        case .asking:
            phase = .waitingForRelease
            return .cancelled
        case .released, .waitingForRelease:
            return nil
        }
    }

    private func isOtherModifierHeld(in flags: NSEvent.ModifierFlags) -> Bool {
        let others = Self.modifiers.subtracting(key.modifier.flag)
        return !flags.isDisjoint(with: others) || flags.rawValue & key.otherSideBit != 0
    }
}
