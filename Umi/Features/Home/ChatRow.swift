import SwiftUI

// A chat's row in the left column. A click opens the chat. Its menu pins or unpins it, renames it, archives or restores
// it, and deletes it after asking. "Rename" puts its name in a field in place, where Return keeps the new name, a click
// elsewhere too, and Esc leaves the name as it was. The dot shows that something new landed in it.
struct ChatRow: View {
    let chat: ChatSummary
    @Environment(Notch.self) private var notch
    @Environment(Conversation.self) private var conversation
    @State private var newName: String?

    var body: some View {
        if let newName {
            RenameField(name: newName) { name in
                self.newName = nil
                guard let name else { return }
                conversation.naming.rename(chat, to: name)
            }
        } else {
            ColumnRow(isSelected: isShown, help: chat.name) {
                Task { await notch.openChat(chat.id, of: conversation) }
            } content: {
                HStack(spacing: 6) {
                    Text(chat.name)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.white.opacity(0.9))
                        .lineLimit(1)
                        .truncationMode(.tail)
                    Spacer(minLength: 0)
                    if chat.marks.hasDot {
                        NewDot()
                    }
                }
                .animation(.easeOut(duration: 0.2), value: chat.marks.hasDot)
            }
            .contextMenu {
                Button(chat.marks.isPinned ? "Unpin" : "Pin", action: togglePin)
                Button("Rename", action: startRenaming)
                Button(chat.marks.isArchived ? "Restore" : "Archive", action: toggleArchive)
                Divider()
                Button("Delete…", role: .destructive, action: askToDelete)
            }
            .accessibilityLabel(chat.name)
            .accessibilityValue(chat.marks.hasDot ? "New" : "")
            .accessibilityAction(named: chat.marks.isPinned ? "Unpin" : "Pin", togglePin)
            .accessibilityAction(named: "Rename", startRenaming)
            .accessibilityAction(named: chat.marks.isArchived ? "Restore" : "Archive", toggleArchive)
            .accessibilityAction(named: "Delete", askToDelete)
        }
    }

    private var isShown: Bool {
        notch.windowContent == .chat && conversation.currentChatID == chat.id
    }

    private func startRenaming() {
        newName = chat.name
    }

    private func togglePin() {
        if chat.marks.isPinned {
            conversation.unpin(chat.id)
        } else {
            conversation.pin(chat.id)
        }
    }

    private func toggleArchive() {
        if chat.marks.isArchived {
            conversation.restore(chat.id)
        } else {
            conversation.archive(chat.id)
        }
    }

    private func askToDelete() {
        notch.askToDelete(chat)
    }
}

// Something new landed in the chat while the user was elsewhere; opening the chat clears it.
private struct NewDot: View {
    var body: some View {
        Circle()
            .fill(Color.blue)
            .frame(width: 7, height: 7)
            .transition(.scale.combined(with: .opacity))
            .accessibilityHidden(true)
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
