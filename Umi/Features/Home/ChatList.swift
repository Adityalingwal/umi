import SwiftUI

// The chats in the left column, by day, newest activity first.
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
                ChatRow(chat: chat, isSelected: isShown(chat))
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
    }

    private func isShown(_ chat: ChatSummary) -> Bool {
        notch.windowContent == .chat && conversation.currentChatID == chat.id
    }
}
