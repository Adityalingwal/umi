import SwiftUI

// "Archived" at the bottom of the left column, shown only while a chat is archived. It is folded until clicked, and
// folded again each time the window opens.
struct ArchivedList: View {
    let chats: [ChatSummary]
    @State private var isOpen = false

    var body: some View {
        if !chats.isEmpty {
            ArchivedHeader(isOpen: isOpen) { isOpen.toggle() }
            if isOpen {
                ForEach(chats) { chat in
                    ChatRow(chat: chat)
                        .transition(.opacity.combined(with: .move(edge: .top)))
                }
            }
        }
    }
}

private struct ArchivedHeader: View {
    let isOpen: Bool
    let toggle: () -> Void

    var body: some View {
        Button(action: toggle) {
            HStack(spacing: 4) {
                Text("Archived")
                    .font(.system(size: 11, weight: .semibold))
                Image(systemName: "chevron.right")
                    .font(.system(size: 8, weight: .bold))
                    .rotationEffect(.degrees(isOpen ? 90 : 0))
                Spacer(minLength: 0)
            }
            .foregroundStyle(.white.opacity(0.45))
            .padding(.horizontal, 10)
            .padding(.top, 14)
            .padding(.bottom, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .animation(.easeOut(duration: 0.15), value: isOpen)
        .accessibilityLabel("Archived")
        .accessibilityValue(isOpen ? "Open" : "Folded")
        .accessibilityAddTraits(.isHeader)
    }
}
