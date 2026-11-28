import SwiftUI

// The chat takes files dropped on it; while files are dragged over it, it says so.
struct FileDropArea: ViewModifier {
    let place: AskPlace
    @Environment(Notch.self) private var notch
    @Environment(Conversation.self) private var conversation
    @State private var isTargeted = false

    func body(content: Content) -> some View {
        content
            .overlay {
                if isTargeted {
                    DropHint()
                        .transition(.opacity)
                }
            }
            .animation(.easeOut(duration: 0.15), value: isTargeted)
            .dropDestination(for: URL.self) { urls, _ in
                notch.dropFiles(urls, into: conversation, in: place)
            } isTargeted: { isTargeted = $0 }
    }
}

private struct DropHint: View {
    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: "arrow.down.doc")
                .font(.system(size: 26, weight: .regular))
            Text("Drop to ask Umi about it")
                .font(.system(size: 13, weight: .medium))
        }
        .foregroundStyle(.white.opacity(0.9))
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.black.opacity(0.72), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(.white.opacity(0.45), style: StrokeStyle(lineWidth: 1.5, dash: [6, 5]))
        }
        .padding(8)
        .allowsHitTesting(false)
    }
}
