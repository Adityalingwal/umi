import SwiftUI
import WebKit

struct BoardWebView: NSViewRepresentable {
    let drawing: ShownDrawing

    func makeCoordinator() -> BoardWebCoordinator {
        BoardWebCoordinator()
    }

    func makeNSView(context: Context) -> WKWebView {
        context.coordinator.start()
    }

    func updateNSView(_ view: WKWebView, context: Context) {
        context.coordinator.show(drawing)
    }

    static func dismantleNSView(_ view: WKWebView, coordinator: BoardWebCoordinator) {
        coordinator.stop()
    }
}
