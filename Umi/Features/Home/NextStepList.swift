import SwiftUI

// The questions the newest answer suggests, one row each under it; a click asks that question in this chat as if typed.
struct NextStepList: View {
    private static let roomBeside = 56.0

    let questions: [String]
    let place: AskPlace
    @Environment(Notch.self) private var notch
    @Environment(Conversation.self) private var conversation

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                ForEach(questions, id: \.self) { question in
                    NextStepRow(question: question) {
                        notch.askNextStep(question, in: conversation, from: place)
                    }
                }
            }
            Spacer(minLength: Self.roomBeside)
        }
        .transition(.opacity)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Next steps")
    }
}

private struct NextStepRow: View {
    private static let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)

    let question: String
    let ask: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: ask) {
            HStack(spacing: 6) {
                Image(systemName: "arrow.turn.down.right")
                    .font(.system(size: 10, weight: .semibold))
                Text(question)
                    .font(.system(size: 12, weight: .medium))
                    .multilineTextAlignment(.leading)
                    .lineLimit(2)
            }
            .foregroundStyle(.white.opacity(0.85))
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(.white.opacity(isHovered ? 0.16 : 0.09), in: Self.shape)
            .contentShape(Self.shape)
            .animation(.easeOut(duration: 0.12), value: isHovered)
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .accessibilityLabel(question)
        .accessibilityHint("Asks this question")
    }
}
