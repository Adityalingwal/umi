import AppKit

final class ChatWindow: NSWindow {
    var pastesFiles: () -> Bool = { false }
    var startsNewChat: () -> Void = {}
    var findsInChats: () -> Void = {}

    // Umi has no main menu, so the window takes the standard window keys itself.
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        switch EditingKeys.commandLetter(of: event) {
        case "v" where pastesFiles():
            return true
        case "n":
            startsNewChat()
            return true
        case "f":
            findsInChats()
            return true
        case "w":
            performClose(nil)
            return true
        case "m":
            performMiniaturize(nil)
            return true
        case "q":
            NSApp.terminate(nil)
            return true
        default:
            guard let action = EditingKeys.action(for: event) else {
                return super.performKeyEquivalent(with: event)
            }
            return NSApp.sendAction(action, to: nil, from: self)
        }
    }
}
