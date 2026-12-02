import SwiftUI

// Where an answer drew, in the chat: "Drew <title>" with a small drawing icon, or a cube for a 3D model. A click stops
// whatever is being answered and says the drawing again on the board; one whose file is gone says it can't be found.
struct DrewLine: View {
    let drawing: ChatDrawing
    @Environment(Notch.self) private var notch
    @Environment(Conversation.self) private var conversation
    @State private var isMissing = false
    @State private var isHovered = false

    var body: some View {
        Button {
            Task { await replay() }
        } label: {
            DrewLabel(drawing: drawing, isMissing: isMissing, isHovered: isHovered)
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .help(isMissing ? "This drawing can't be found" : "Show \(drawing.title) again")
        .accessibilityLabel("Drew \(drawing.title)")
        .accessibilityHint(isMissing ? "Can't be found" : "Shows the drawing again with the voice")
        .task(id: drawing.id) { await check() }
    }

    private func check() async {
        isMissing = !(await conversation.hasDrawingFile(
            drawing.id, inChat: conversation.currentChatID, isModel: drawing.isModel
        ))
    }

    private func replay() async {
        await check()
        guard !isMissing else { return }
        notch.replayDrawing(drawing.id, in: conversation)
    }
}

private struct DrewLabel: View {
    let drawing: ChatDrawing
    let isMissing: Bool
    let isHovered: Bool

    private var symbol: String {
        isMissing ? "exclamationmark.triangle" : (drawing.isModel ? "cube" : "pencil.and.scribble")
    }

    var body: some View {
        HStack(spacing: 7) {
            Image(systemName: symbol)
                .font(.system(size: 12))
            Text("Drew \(drawing.title)")
                .font(.system(size: 13))
                .lineLimit(2)
                .strikethrough(isMissing)
            if isMissing {
                Text("Can't be found")
                    .font(.system(size: 11))
                    .foregroundStyle(.white.opacity(0.5))
            }
        }
        .foregroundStyle(.white.opacity(isMissing ? 0.5 : 1))
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(
            Color(white: isHovered && !isMissing ? 0.26 : 0.19),
            in: RoundedRectangle(cornerRadius: 16, style: .continuous)
        )
        .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .animation(.easeOut(duration: 0.12), value: isHovered)
        .animation(.easeOut(duration: 0.15), value: isMissing)
    }
}
