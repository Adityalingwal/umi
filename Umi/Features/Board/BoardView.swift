import SwiftUI

struct BoardView: View {
    @Environment(BoardContent.self) private var content

    var body: some View {
        ZStack {
            if let model = content.model {
                BoardPaper.modelColor
                ModelSceneView(scene: model)
                    .id(ObjectIdentifier(model))
                    .accessibilityLabel(content.summary)
            } else {
                BoardPaper.color
                BoardWebView(drawing: content.shown)
                    .accessibilityLabel(content.summary)
            }
            if content.isWaiting {
                DrawingStatus(text: content.model == nil ? "Drawing…" : "Building…")
                    .padding(.bottom, content.isEmpty ? 0 : 18)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: content.isEmpty ? .center : .bottom)
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.25), value: content.isWaiting)
    }
}

private struct DrawingStatus: View {
    let text: String

    var body: some View {
        HStack(spacing: 8) {
            ProgressView()
                .controlSize(.small)
            Text(text)
                .font(.system(size: 15, weight: .medium, design: .rounded))
                .foregroundStyle(BoardPaper.ink)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(.white, in: .capsule)
        .shadow(color: .black.opacity(0.08), radius: 8, y: 2)
        .accessibilityElement(children: .combine)
    }
}
