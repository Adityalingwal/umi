import WebKit

// The model is to be turned and zoomed with the mouse, not to be looked into: the page has no context menu.
final class ModelWebPage: WKWebView {
    override func willOpenMenu(_ menu: NSMenu, with event: NSEvent) {
        menu.removeAllItems()
    }
}
