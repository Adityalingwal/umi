import AppKit
import Testing
@testable import Umi

struct ModelDropTests {
    @Test func theModelViewIsRegisteredForNoDropEvenOnceInAWindow() {
        let scene = ModelScene()
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 300, height: 200),
            styleMask: [.titled],
            backing: .buffered,
            defer: true
        )
        window.contentView = scene.webView
        scene.webView.registerForDraggedTypes([.fileURL, .string, .URL])
        #expect(scene.webView.registeredDraggedTypes.isEmpty)
        window.contentView = nil
    }
}
