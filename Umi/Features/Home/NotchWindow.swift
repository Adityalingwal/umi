import AppKit

final class NotchWindow: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    // Esc reaches Umi through the key listener, which stops the answer or closes the panel.
    override func cancelOperation(_ sender: Any?) {}

    var pastesFiles: () -> Bool = { false }
    var startsNewChat: () -> Void = {}

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        switch EditingKeys.commandLetter(of: event) {
        case "v" where pastesFiles():
            return true
        case "n":
            startsNewChat()
            return true
        default:
            break
        }
        guard let action = EditingKeys.action(for: event) else {
            return super.performKeyEquivalent(with: event)
        }
        return NSApp.sendAction(action, to: nil, from: self)
    }

    // The window sits over the menu bar, where AppKit would otherwise push it down.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
        frameRect
    }
}
