import SwiftUI

// The files waiting above the text field for the next question, each with an "x" to take it away.
struct WaitingFilesRow: View {
    @Environment(Conversation.self) private var conversation

    var body: some View {
        if !conversation.waitingFiles.isEmpty {
            ScrollView(.horizontal) {
                HStack(spacing: 6) {
                    ForEach(conversation.waitingFiles) { file in
                        WaitingFileChip(file: file.sent) { conversation.removeWaitingFile(file.id) }
                            .transition(.opacity.combined(with: .scale(scale: 0.9)))
                    }
                }
            }
            .scrollIndicators(.never)
            .frame(height: WaitingFileChip.height)
            .padding(.bottom, 8)
            .animation(.easeOut(duration: 0.15), value: conversation.waitingFiles.map(\.id))
        }
    }
}

private struct WaitingFileChip: View {
    static let height = 26.0

    let file: SentFile
    let remove: () -> Void
    @State private var isHovered = false

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: FileSymbol.name(for: file))
                .font(.system(size: 11))
                .foregroundStyle(.white.opacity(0.7))
            Text(file.name)
                .font(.system(size: 12))
                .foregroundStyle(.white.opacity(0.9))
                .lineLimit(1)
                .truncationMode(.middle)
                .frame(maxWidth: 180, alignment: .leading)
            Button(action: remove) {
                Image(systemName: "xmark")
                    .font(.system(size: 8, weight: .bold))
                    .foregroundStyle(.white.opacity(isHovered ? 0.9 : 0.55))
                    .frame(width: 16, height: 16)
                    .background(.white.opacity(isHovered ? 0.2 : 0.1), in: Circle())
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .help("Remove \(file.name)")
            .accessibilityLabel("Remove \(file.name)")
        }
        .padding(.leading, 9)
        .padding(.trailing, 4)
        .frame(height: Self.height)
        .background(.white.opacity(isHovered ? 0.16 : 0.1), in: Capsule())
        .onHover { isHovered = $0 }
        .animation(.easeOut(duration: 0.12), value: isHovered)
        .help(file.name)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Waiting file \(file.name)")
    }
}
