import SwiftUI

// A chat's row in the left column. A click opens the chat; "Rename" in its menu puts its name in a field in place,
// where Return keeps the new name, a click elsewhere too, and Esc leaves the name as it was.
struct ChatRow: View {
    let chat: ChatSummary
    let isSelected: Bool
    @Environment(Notch.self) private var notch
    @Environment(Conversation.self) private var conversation
    @State private var newName: String?
    // Shown while the new name is being kept, so the old one does not flash back.
    @State private var keptName: String?

    var body: some View {
        if let newName {
            RenameField(name: newName) { name in
                self.newName = nil
                guard let name else { return }
                keptName = ChatNames.oneLine(name)
                Task {
                    await conversation.naming.rename(chat, to: name)
                    keptName = nil
                }
            }
        } else {
            ColumnRow(isSelected: isSelected, help: chat.name) {
                Task { await notch.openChat(chat.id, of: conversation) }
            } content: {
                Text(keptName ?? chat.name)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.white.opacity(0.9))
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            .contextMenu {
                Button("Rename") { startRenaming() }
            }
            .accessibilityLabel(chat.name)
            .accessibilityAction(named: "Rename") { startRenaming() }
        }
    }

    private func startRenaming() {
        newName = chat.name
    }
}

// The name in a field, all of it selected. It ends once: with the new name, or with nil when the name stays.
private struct RenameField: View {
    let ended: (String?) -> Void
    @State private var name: String
    @State private var selection: TextSelection?
    @State private var hasEnded = false
    @FocusState private var isFocused: Bool

    init(name: String, ended: @escaping (String?) -> Void) {
        self.ended = ended
        _name = State(initialValue: name)
    }

    var body: some View {
        TextField("Chat name", text: $name, selection: $selection)
            .textFieldStyle(.plain)
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(.white)
            .focused($isFocused)
            .onSubmit { end(with: name) }
            .onKeyPress(.escape) {
                end(with: nil)
                return .handled
            }
            .onChange(of: isFocused) {
                guard !isFocused else { return }
                end(with: name)
            }
            .onAppear {
                isFocused = true
                selection = TextSelection(range: name.startIndex..<name.endIndex)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(.white.opacity(0.25), lineWidth: 1)
            )
            .accessibilityLabel("Chat name")
    }

    private func end(with name: String?) {
        guard !hasEnded else { return }
        hasEnded = true
        ended(name)
    }
}
