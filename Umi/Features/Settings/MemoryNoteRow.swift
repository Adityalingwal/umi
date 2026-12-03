import SwiftUI

// One note: its kind, its words editable in place, and a delete button. An edit that passes the size limit is not kept.
struct MemoryNoteRow: View {
    let note: MemoryNote
    @Environment(UmiSettings.self) private var settings
    @State private var draft: String
    @State private var problem: String?
    @FocusState private var isEditing: Bool

    init(note: MemoryNote) {
        self.note = note
        _draft = State(initialValue: note.text)
    }

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text(note.kind.title)
                    .font(.system(size: 11))
                    .foregroundStyle(.white.opacity(0.5))
                TextField("Note", text: $draft, axis: .vertical)
                    .textFieldStyle(.plain)
                    .font(.system(size: 13))
                    .foregroundStyle(.white)
                    .focused($isEditing)
                    .onSubmit(commit)
                    .accessibilityLabel("\(note.kind.title) note")
                if let problem {
                    Text(problem)
                        .font(.system(size: 11))
                        .foregroundStyle(.orange)
                }
            }
            Spacer(minLength: 0)
            Button {
                settings.memory.delete(note.id)
            } label: {
                Image(systemName: "trash")
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.6))
                    .frame(width: 24, height: 24)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Delete this note")
            .accessibilityLabel("Delete note")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .onChange(of: isEditing) {
            if !isEditing {
                commit()
            }
        }
        .onChange(of: note.text) { draft = note.text }
    }

    private func commit() {
        switch settings.memory.edit(note.id, to: draft) {
        case .kept, .unchanged:
            problem = nil
        case .empty:
            problem = "A note cannot be empty."
            draft = note.text
        case .tooLong:
            problem = "Not kept: it would use more than \(MemoryLimit.characters) characters."
            draft = note.text
        }
    }
}
