import WebKit

// The model is to be turned and zoomed with the mouse, not to be looked into: the page has no context menu, and it
// takes no drop, so a file or text dropped on it from outside never reaches the page.
final class ModelWebPage: WKWebView {
    override func willOpenMenu(_ menu: NSMenu, with event: NSEvent) {
        menu.removeAllItems()
    }

    override func registerForDraggedTypes(_ newTypes: [NSPasteboard.PasteboardType]) {}

    override func draggingEntered(_ sender: any NSDraggingInfo) -> NSDragOperation {
        []
    }

    override func draggingUpdated(_ sender: any NSDraggingInfo) -> NSDragOperation {
        []
    }

    override func prepareForDragOperation(_ sender: any NSDraggingInfo) -> Bool {
        false
    }

    override func performDragOperation(_ sender: any NSDraggingInfo) -> Bool {
        false
    }
}
