import SwiftUI

// The chats in the left column: the pinned ones first, in pin order, then the rest by day, newest activity first.
struct ChatList: View {
    let sections: ChatSections

    var body: some View {
        if sections.pinned.isEmpty, sections.days.isEmpty {
            ColumnEmptyLine(text: "No chats yet")
                .padding(.top, 8)
        }
        if !sections.pinned.isEmpty {
            ColumnHeader(title: "Pinned")
            ForEach(sections.pinned) { chat in
                ChatRow(chat: chat)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        ForEach(sections.days) { day in
            ColumnHeader(title: day.title)
            ForEach(day.chats) { chat in
                ChatRow(chat: chat)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
    }
}
