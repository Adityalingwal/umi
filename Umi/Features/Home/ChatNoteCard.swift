import SwiftUI

// The note a chat started from, at its top: what the brain took along from the earlier chat, with the files that came
// with it.
struct ChatNoteCard: View {
    static let heading = "From the earlier chat"

    let note: ChatNote
    let files: [SentFile]

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(Self.heading, systemImage: "arrow.turn.down.right")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.white.opacity(0.5))
            Text(note.text)
                .font(.system(size: 13))
                .foregroundStyle(.white.opacity(0.85))
                .fixedSize(horizontal: false, vertical: true)
            ForEach(files) { file in
                SentFileChip(file: file, ink: .white)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(.white.opacity(0.12))
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Self.heading)
    }
}
