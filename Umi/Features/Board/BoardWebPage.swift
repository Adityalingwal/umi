import WebKit

// The drawing is only to be looked at: no click, scroll, selection or menu reaches the page.
final class BoardWebPage: WKWebView {
    override func hitTest(_ point: NSPoint) -> NSView? {
        nil
    }
}
