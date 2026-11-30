import SwiftUI

// The window's left column: "+" for a new chat, the chats by day, then the jobs.
struct WindowColumn: View {
    static let width = 200.0

    @Environment(Conversation.self) private var conversation
    @Environment(Jobs.self) private var jobs

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            NewChatRow()
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 2) {
                    ChatList()
                    JobList()
                }
                .padding(.bottom, 8)
            }
            .scrollIndicators(.never)
        }
        .padding(.horizontal, 8)
        .padding(.top, 6)
        .frame(width: Self.width)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(.white.opacity(0.04))
        .animation(.easeOut(duration: 0.2), value: conversation.chats.map(\.id))
        .animation(.easeOut(duration: 0.2), value: jobs.all.map(\.id))
    }
}

// Lit while the current chat is the empty one it made, so a second click makes no second empty chat.
private struct NewChatRow: View {
    @Environment(Notch.self) private var notch
    @Environment(Conversation.self) private var conversation

    var body: some View {
        ColumnRow(
            isSelected: notch.windowContent == .chat && conversation.messages.isEmpty,
            help: "New chat (⌘N)"
        ) {
            notch.startNewChat(in: conversation, from: .window)
        } content: {
            Label("New chat", systemImage: "plus")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.white.opacity(0.9))
        }
        .accessibilityLabel("New chat")
    }
}
