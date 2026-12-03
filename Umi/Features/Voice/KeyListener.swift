import AppKit
import Carbon.HIToolbox
import OSLog

final class KeyListener {
    private static let escapeKeyCode = UInt16(kVK_Escape)
    private static let accessCheckInterval = Duration.seconds(1)
    // Clicks are heard only so that Command+click is not taken for a Command press.
    private static let events: NSEvent.EventTypeMask = [
        .flagsChanged, .keyDown, .leftMouseDown, .rightMouseDown, .otherMouseDown
    ]

    let holds: AsyncStream<HoldEvent>
    let escapes: AsyncStream<Void>
    let typingPresses: AsyncStream<Void>

    private let accessibility: AccessibilityPermission
    private let keys: ChosenKeys
    private let holdContinuation: AsyncStream<HoldEvent>.Continuation
    private let escapeContinuation: AsyncStream<Void>.Continuation
    private let typingContinuation: AsyncStream<Void>.Continuation
    private let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Umi", category: "Voice")
    private var hold: TalkHold
    private var doublePress: ModifierDoublePress
    private var monitors: [Any] = []
    private var isHearingHold = false
    private var waitingForAccess: Task<Void, Never>?
    private var settling: Task<Void, Never>?

    init(accessibility: AccessibilityPermission, keys: ChosenKeys) {
        self.accessibility = accessibility
        self.keys = keys
        hold = TalkHold(key: keys.talk)
        doublePress = ModifierDoublePress(modifier: keys.typing)
        (holds, holdContinuation) = AsyncStream.makeStream(of: HoldEvent.self)
        (escapes, escapeContinuation) = AsyncStream.makeStream(of: Void.self)
        (typingPresses, typingContinuation) = AsyncStream.makeStream(of: Void.self)
    }

    func start() {
        guard waitingForAccess == nil, monitors.isEmpty else { return }
        listenInUmi()
        waitingForAccess = Task { [weak self, accessibility] in
            while accessibility.currentAccess() != .allowed {
                try? await Task.sleep(for: Self.accessCheckInterval)
                guard !Task.isCancelled else { return }
            }
            self?.listenInOtherApps()
        }
    }

    func stop() {
        waitingForAccess?.cancel()
        waitingForAccess = nil
        settling?.cancel()
        settling = nil
        monitors.forEach(NSEvent.removeMonitor)
        monitors = []
        isHearingHold = false
        holdContinuation.finish()
        escapeContinuation.finish()
        typingContinuation.finish()
    }

    // Keys typed into Umi's own panel reach it without the Accessibility grant, so Esc works there before it.
    private func listenInUmi() {
        let umi = NSEvent.addLocalMonitorForEvents(matching: Self.events) { [weak self] event in
            self?.handle(event)
            return event
        }
        monitors = [umi].compactMap(\.self)
        logger.notice("Listening for Esc in Umi's own windows")
    }

    // Without the grant a release in another app goes unseen, so a hold is heard only once both monitors run.
    private func listenInOtherApps() {
        waitingForAccess = nil
        let otherApps = NSEvent.addGlobalMonitorForEvents(matching: Self.events) { [weak self] event in
            self?.handle(event)
        }
        monitors += [otherApps].compactMap(\.self)
        isHearingHold = true
        logger.notice("Listening for the talk key, now \(self.keys.talk.title, privacy: .public)")
    }

    // Secure input hides other apps' key presses, so a shortcut typed there looks like the modifier alone.
    private func modifierPressedTwice(_ modifier: ModifierKey) {
        guard !IsSecureEventInputEnabled() else {
            logger.notice("\(modifier.title, privacy: .public) was pressed twice in secure input, so it is ignored")
            return
        }
        logger.notice("\(modifier.title, privacy: .public) was pressed twice")
        typingContinuation.yield()
    }

    // A new choice is used from the next press: a hold under way keeps its key.
    private func useChosenKeys() {
        if !hold.isKeyDown, hold.key != keys.talk {
            hold = TalkHold(key: keys.talk)
        }
        if doublePress.modifier != keys.typing {
            doublePress = ModifierDoublePress(modifier: keys.typing)
        }
    }

    private func handle(_ event: NSEvent) {
        switch event.type {
        case .flagsChanged:
            useChosenKeys()
            let flags = event.modifierFlags
            if doublePress.modifiersChanged(keyCode: event.keyCode, flags: flags, at: event.timestamp) {
                modifierPressedTwice(doublePress.modifier)
            }
            guard isHearingHold else { return }
            let wasSettling = hold.isSettling
            let change = hold.modifiersChanged(keyCode: event.keyCode, flags: flags, at: event.timestamp)
            if hold.isSettling, !wasSettling {
                if NSEvent.pressedMouseButtons == 0 {
                    waitForSettle()
                } else {
                    _ = hold.anotherInput()
                }
            }
            if let change {
                holdContinuation.yield(change)
            }
        case .leftMouseDown, .rightMouseDown, .otherMouseDown:
            doublePress.otherInput()
            _ = otherInputDuringHold()
        case .keyDown:
            doublePress.otherInput()
            let cancelled = otherInputDuringHold()
            if event.keyCode == Self.escapeKeyCode, !cancelled {
                escapeContinuation.yield()
            }
        default:
            return
        }
    }

    // True when the press cancelled a question that had begun.
    private func otherInputDuringHold() -> Bool {
        guard let cancel = hold.anotherInput() else { return false }
        holdContinuation.yield(cancel)
        return true
    }

    private func waitForSettle() {
        settling?.cancel()
        settling = Task { [weak self] in
            try? await Task.sleep(for: .seconds(TalkHold.settleTime))
            guard !Task.isCancelled else { return }
            self?.settleTimePassed()
        }
    }

    private func settleTimePassed() {
        if let began = hold.settled(at: ProcessInfo.processInfo.systemUptime) {
            holdContinuation.yield(began)
        }
    }
}
