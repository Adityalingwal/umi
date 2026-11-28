import SwiftUI

// A file sent with a question, inside the user's bubble. A click opens it from where it is;
// a moved or deleted file says it can't be found, and a pasted picture has no file to open.
struct SentFileChip: View {
    let file: SentFile
    @Environment(Notch.self) private var notch
    @State private var isMissing = false
    @State private var isHovered = false
    @State private var clicks = 0

    var body: some View {
        if file.place == nil {
            SentFileLabel(file: file, isMissing: false, isHovered: false)
                .help("A pasted picture is not kept, so it can't be opened")
                .accessibilityLabel(file.name)
        } else {
            Button {
                clicks += 1
            } label: {
                SentFileLabel(file: file, isMissing: isMissing, isHovered: isHovered)
            }
            .buttonStyle(.plain)
            .onHover { isHovered = $0 }
            .help(isMissing ? "\(file.name) can't be found where it was" : "Open \(file.name)")
            .accessibilityLabel("Open \(file.name)")
            .accessibilityValue(isMissing ? "Can't be found" : "")
            .task(id: clicks) {
                isMissing = clicks == 0 ? !notch.canFind(file) : !(await notch.openFile(file))
            }
        }
    }
}

private struct SentFileLabel: View {
    let file: SentFile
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
                    .foregroundStyle(.black.opacity(0.5))
                    .transition(.opacity)
            }
        }
        .foregroundStyle(.black.opacity(isMissing ? 0.5 : 0.8))
        .padding(.horizontal, 9)
        .frame(height: 24)
        .background(.black.opacity(isHovered && !isMissing ? 0.14 : 0.08), in: Capsule())
        .contentShape(Capsule())
        .animation(.easeOut(duration: 0.12), value: isHovered)
        .animation(.easeOut(duration: 0.15), value: isMissing)
    }
}
