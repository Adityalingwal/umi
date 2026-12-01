import SwiftUI

struct ChatGroupView: View {
    let group: ChatGroup
    // A search result's message, lit for a moment after the chat scrolled to it.
    let litMessage: ChatMessage.ID?

    var body: some View {
        VStack(spacing: 6) {
            Text(group.timeText(now: .now, calendar: .current))
                .font(.system(size: 11))
                .foregroundStyle(.white.opacity(0.45))
                .padding(.top, 6)
            ForEach(group.messages) { message in
                MessageView(message: message)
                    .background {
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .fill(.white.opacity(litMessage == message.id ? 0.14 : 0))
                            .padding(-5)
                    }
                    .id(MessagePlace(messageID: message.id))
            }
        }
    }
}

// The scroll id of a message: a group's own id is its first message's id, so this one is of another type.
struct MessagePlace: Hashable {
    let messageID: ChatMessage.ID
}

private struct MessageView: View {
    let message: ChatMessage

    var body: some View {
        if let note = message.note {
            ChatNoteCard(note: note, files: message.files)
        } else {
            ChatBubble(message: message)
        }
    }
}
