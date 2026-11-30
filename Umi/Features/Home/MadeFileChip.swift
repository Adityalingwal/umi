import SwiftUI

// A file a job made, under Umi's line about the job's end. A click opens it as the card's "Open" does; a file that is
// no longer in the job's folder says it can't be found.
struct MadeFileChip: View {
    let name: String
    let jobID: UUID
    @Environment(Jobs.self) private var jobs
    @State private var kind: JobFile.Kind?
    @State private var isMissing = false
    @State private var isHovered = false

    var body: some View {
        Button {
            Task { await open() }
        } label: {
            MadeFileLabel(name: name, kind: kind, isMissing: isMissing, isHovered: isHovered)
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .help(helpText)
        .accessibilityLabel("Open \(name)")
        .accessibilityValue(isMissing ? "Can't be found" : "")
        .task(id: name) { await check() }
    }

    private var helpText: String {
        if isMissing { return "\(name) can't be found in the job's folder" }
        return kind == .document ? "Open \(name)" : "Show \(name) in Finder"
    }

    private func check() async {
        kind = await jobs.kind(ofFileNamed: name, of: jobID)
        isMissing = kind == nil
    }

    private func open() async {
        isMissing = !(await jobs.open(fileNamed: name, of: jobID))
    }
}

private struct MadeFileLabel: View {
    let name: String
    let kind: JobFile.Kind?
    let isMissing: Bool
    let isHovered: Bool

    private var symbol: String {
        if isMissing { return "exclamationmark.triangle" }
        return kind == .document ? "doc.text" : "doc"
    }

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: symbol)
                .font(.system(size: 11))
            Text(name)
                .font(.system(size: 12, weight: .medium))
                .lineLimit(1)
                .truncationMode(.middle)
                .strikethrough(isMissing)
            if isMissing {
                Text("Can't be found")
                    .font(.system(size: 11))
                    .foregroundStyle(.white.opacity(0.5))
                    .transition(.opacity)
            }
        }
        .foregroundStyle(.white.opacity(isMissing ? 0.5 : 0.85))
        .padding(.horizontal, 9)
        .frame(height: 24)
        .background(.white.opacity(isHovered && !isMissing ? 0.16 : 0.09), in: Capsule())
        .contentShape(Capsule())
        .animation(.easeOut(duration: 0.12), value: isHovered)
        .animation(.easeOut(duration: 0.15), value: isMissing)
    }
}
