import AppKit

struct ModifierDoublePress {
    private static let longestTap: TimeInterval = 0.3
    private static let longestGap: TimeInterval = 0.4
    // Caps Lock is left out, so it never spoils a tap.
    private static let modifiers: NSEvent.ModifierFlags = [.command, .shift, .option, .control]

    let modifier: ModifierKey
    private var pressedAt: TimeInterval?
    private var lastTapEndedAt: TimeInterval?

    init(modifier: ModifierKey) {
        self.modifier = modifier
    }

    // True on the release that ends the second of two taps.
    mutating func modifiersChanged(keyCode: UInt16, flags: NSEvent.ModifierFlags, at time: TimeInterval) -> Bool {
        let held = flags.intersection(Self.modifiers)
        guard modifier.keyCodes.contains(keyCode) else {
            forget()
            return false
        }
        if held == modifier.flag, pressedAt == nil {
            pressedAt = time
            return false
        }
        guard !held.contains(modifier.flag), let pressedAt else {
            forget()
            return false
        }
        self.pressedAt = nil
        guard time - pressedAt <= Self.longestTap else {
            lastTapEndedAt = nil
            return false
        }
        if let lastTapEndedAt, pressedAt - lastTapEndedAt <= Self.longestGap {
            self.lastTapEndedAt = nil
            return true
        }
        lastTapEndedAt = time
        return false
    }

    // A key or a click between the presses makes the modifier part of a shortcut.
    mutating func otherInput() {
        forget()
    }

    private mutating func forget() {
        pressedAt = nil
        lastTapEndedAt = nil
    }
}
