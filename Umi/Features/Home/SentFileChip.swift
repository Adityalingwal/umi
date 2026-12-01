import SwiftUI

// A file sent with a question, inside the user's bubble, or taken along to a new chat, on its note's card. A click
// opens it from where it is; a moved or deleted file says it can't be found, and a pasted picture has no file to open.
struct SentFileChip: View {
    let file: SentFile
    // The colour of its words: black on the user's light bubble, white on a dark card.
    var ink = Color.black
    @Environment(Notch.self) private var notch
    @State private var isMissing = false
    @State private var isHovered = false

    var body: some View {
        if file.place == nil {
            SentFileLabel(file: file, ink: ink, isMissing: false, isHovered: false)
                .help("A pasted picture can't be opened")
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(file.name)
        } else {
            Button {
                isMissing = !notch.openFile(file)
            } label: {
                SentFileLabel(file: file, ink: ink, isMissing: isMissing, isHovered: isHovered)
            }
            .buttonStyle(.plain)
            .onHover { isHovered = $0 }
            .help(isMissing ? "\(file.name) can't be found where it was" : "Open \(file.name)")
            .accessibilityLabel("Open \(file.name)")
            .accessibilityValue(isMissing ? "Can't be found" : "")
            .task(id: file.id) { isMissing = !notch.canFind(file) }
        }
    }
}

private struct SentFileLabel: View {
    let file: SentFile
    let ink: Color
    let isMissing: Bool
    let isHovered: Bool

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: isMissing ? "exclamationmark.triangle" : FileSymbol.name(for: file))
                .font(.system(size: 11))
            Text(file.name)
                .font(.system(size: 12, weight: .medium))
                .lineLimit(1)
                .truncationMode(.middle)
                .strikethrough(isMissing)
            if isMissing {
                Text("Can't be found")
                    .font(.system(size: 11))
                    .foregroundStyle(ink.opacity(0.5))
                    .transition(.opacity)
            }
        }
        .foregroundStyle(ink.opacity(isMissing ? 0.5 : 0.8))
        .padding(.horizontal, 9)
        .frame(height: 24)
        .background(ink.opacity(isHovered && !isMissing ? 0.14 : 0.08), in: Capsule())
        .contentShape(Capsule())
        .animation(.easeOut(duration: 0.12), value: isHovered)
        .animation(.easeOut(duration: 0.15), value: isMissing)
    }
}
