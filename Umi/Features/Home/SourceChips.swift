import SwiftUI

// The web pages an answer used, under its bubble, side by side and wrapping onto the next row on a narrow chat.
struct SourceChips: View {
    private static let widestChip = 210.0

    let sources: [AnswerSource]

    var body: some View {
        ChipFlow(spacing: 4, widestChild: Self.widestChip) {
            ForEach(sources, id: \.address) { source in
                SourceChip(source: source)
            }
        }
        .padding(.top, 3)
    }
}

// A click opens the page in the browser; the address shows on hover and is never spoken.
private struct SourceChip: View {
    let source: AnswerSource
    @Environment(Notch.self) private var notch
    @State private var isHovered = false

    var body: some View {
        Button {
            notch.openSource(source)
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "link")
                    .font(.system(size: 10, weight: .semibold))
                Text(source.siteName)
                    .font(.system(size: 12, weight: .medium))
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            .foregroundStyle(.white.opacity(0.85))
            .padding(.horizontal, 9)
            .frame(height: 24)
            .background(.white.opacity(isHovered ? 0.16 : 0.09), in: Capsule())
            .contentShape(Capsule())
            .animation(.easeOut(duration: 0.12), value: isHovered)
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .help(source.address.absoluteString)
        .accessibilityLabel("Open \(source.siteName) in the browser")
    }
}
