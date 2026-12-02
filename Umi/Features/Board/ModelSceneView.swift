import SwiftUI

struct ModelSceneView: NSViewRepresentable {
    let scene: ModelScene

    func makeNSView(context: Context) -> ModelWebPage {
        scene.webView
    }

    func updateNSView(_ view: ModelWebPage, context: Context) {}
}
