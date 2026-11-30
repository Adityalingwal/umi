import AppKit
import ApplicationServices
import OSLog

// Reads which file or web page the front window shows, with the Accessibility permission Umi already has, and never
// asks for it. Preview, TextEdit and Chromium browsers name it in the window's AXDocument; Safari only in its address
// field, without the scheme (#108). The log says only the kind, never a name or an address.
nonisolated struct FrontWindowReader: Sendable {
    private struct FrontApp: Sendable {
        let processID: pid_t
        let bundleID: String?
    }

    // A hung app must not hold the question up; a working one answers in well under 100 ms (#108).
    private static let messagingTimeout: Float = 0.5
    private static let safariIDs: Set<String> = ["com.apple.Safari", "com.apple.SafariTechnologyPreview"]
    private static let safariAddressField = "WEB_BROWSER_ADDRESS_AND_SEARCH_FIELD"
    // Safari's window held 31 elements in #108; the address field is near the top.
    private static let mostElementsWalked = 400

    private let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Umi", category: "Turn")

    // Noted at key-down, as the picture is taken, so the question is about the window the user was looking at: the
    // focused window of the front app, and only when it is on the display that is pictured. Umi's own window in front
    // has no document to note.
    @MainActor
    func noteDocument(in workspace: NSWorkspace, on screen: NSScreen) -> Task<FrontWindowDocument?, Never> {
        let front = workspace.frontmostApplication.flatMap { app in
            app.processIdentifier == ProcessInfo.processInfo.processIdentifier
                ? nil : FrontApp(processID: app.processIdentifier, bundleID: app.bundleIdentifier)
        }
        // Accessibility places windows from the top-left corner of the main display, AppKit from its bottom-left.
        let mainHeight = NSScreen.screens.first?.frame.height ?? screen.frame.maxY
        let pictured = CGRect(
            x: screen.frame.minX, y: mainHeight - screen.frame.maxY,
            width: screen.frame.width, height: screen.frame.height
        )
        return Task {
            guard let front else { return nil }
            return await document(in: front, on: pictured)
        }
    }

    @concurrent
    private func document(in app: FrontApp, on pictured: CGRect) async -> FrontWindowDocument? {
        guard AXIsProcessTrusted() else {
            logger.notice("The front window was not read: Accessibility is not allowed")
            return nil
        }
        let started = ContinuousClock.now
        let window = focusedWindow(of: app)
        let isPictured = window.map { isCentred(in: pictured, $0) } ?? false
        let document = isPictured ? window.flatMap { document(in: $0, of: app) } : nil
        let waited = Int((started.duration(to: .now) / .milliseconds(1)).rounded())
        let kind = document?.kind ?? "none"
        logger.notice("The front window was read in \(waited, privacy: .public) ms: document \(kind, privacy: .public)")
        if window != nil, !isPictured {
            logger.notice("The front window is not on the pictured display, so no document is noted")
        }
        return document
    }

    private func focusedWindow(of app: FrontApp) -> AXUIElement? {
        element(AXUIElementCreateApplication(app.processID), kAXFocusedWindowAttribute)
    }

    // A window across two displays belongs to the one that holds its centre.
    private func isCentred(in pictured: CGRect, _ window: AXUIElement) -> Bool {
        var origin = CGPoint.zero
        var size = CGSize.zero
        guard let position = value(window, kAXPositionAttribute), CFGetTypeID(position) == AXValueGetTypeID(),
              let extent = value(window, kAXSizeAttribute), CFGetTypeID(extent) == AXValueGetTypeID(),
              AXValueGetValue(unsafeDowncast(position, to: AXValue.self), .cgPoint, &origin),
              AXValueGetValue(unsafeDowncast(extent, to: AXValue.self), .cgSize, &size) else { return false }
        return pictured.contains(CGPoint(x: origin.x + size.width / 2, y: origin.y + size.height / 2))
    }

    private func document(in window: AXUIElement, of app: FrontApp) -> FrontWindowDocument? {
        if let address = text(window, kAXDocumentAttribute).flatMap(URL.init(string:)) {
            return FrontWindowDocument(address: address)
        }
        guard let bundleID = app.bundleID, Self.safariIDs.contains(bundleID) else { return nil }
        return safariAddress(in: window).flatMap(FrontWindowDocument.init(address:))
    }

    // The field shows the address without its scheme, so https is put in front; a value with a space is a search
    // being typed.
    private func safariAddress(in window: AXUIElement) -> URL? {
        var queue = [window]
        var walked = 0
        while !queue.isEmpty, walked < Self.mostElementsWalked {
            let element = queue.removeFirst()
            walked += 1
            if text(element, kAXIdentifierAttribute) == Self.safariAddressField {
                guard let value = text(element, kAXValueAttribute), !value.isEmpty,
                      !value.contains(where: \.isWhitespace) else { return nil }
                return URL(string: value.contains("://") ? value : "https://" + value)
            }
            queue += children(of: element)
        }
        return nil
    }

    private func value(_ element: AXUIElement, _ attribute: String) -> CFTypeRef? {
        AXUIElementSetMessagingTimeout(element, Self.messagingTimeout)
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success else { return nil }
        return value
    }

    private func element(_ element: AXUIElement, _ attribute: String) -> AXUIElement? {
        guard let value = value(element, attribute), CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        return unsafeDowncast(value, to: AXUIElement.self)
    }

    private func children(of element: AXUIElement) -> [AXUIElement] {
        value(element, kAXChildrenAttribute) as? [AXUIElement] ?? []
    }

    private func text(_ element: AXUIElement, _ attribute: String) -> String? {
        switch value(element, attribute) {
        case let text as String: text
        case let address as URL: address.absoluteString
        default: nil
        }
    }
}
