import SwiftUI

// The chats in the left column, by day, newest activity first. A click opens the chat and makes it current.
struct ChatList: View {
    @Environment(Notch.self) private var notch
    @Environment(Conversation.self) private var conversation

    var body: some View {
        let days = ChatDay.days(of: conversation.chats, now: .now, calendar: .current)
        if days.isEmpty {
            ColumnEmptyLine(text: "No chats yet")
                .padding(.top, 8)
        }
        ForEach(days) { day in
            ColumnHeader(title: day.title)
            ForEach(day.chats) { chat in
                ColumnRow(isSelected: isShown(chat), help: chat.name) {
                    Task { await notch.openChat(chat.id, of: conversation) }
                } content: {
                    Text(chat.name)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.white.opacity(0.9))
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
                .accessibilityLabel(chat.name)
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
    }

    private func isShown(_ chat: ChatSummary) -> Bool {
        notch.windowContent == .chat && conversation.currentChatID == chat.id
    }
}
