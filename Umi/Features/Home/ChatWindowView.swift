import SwiftUI

struct ChatWindowView: View {
    @Environment(Notch.self) private var notch

    var body: some View {
        HStack(spacing: 0) {
            WindowColumn()
            Rectangle()
                .fill(.white.opacity(0.08))
                .frame(width: 1)
            VStack(spacing: 0) {
                WindowTopRow(content: notch.windowContent)
                Group {
                    switch notch.windowContent {
                    case .chat: WindowChat()
                    case .job(let jobID): JobPage(jobID: jobID).id(jobID)
                    case .settings: SettingsView()
                    }
                }
                .transition(.opacity)
                .animation(.easeOut(duration: 0.15), value: notch.windowContent)
            }
            .frame(minWidth: 380)
        }
        .frame(minHeight: 360)
        .background(Color.black)
    }
}

private struct WindowTopRow: View {
    let content: HomeContent
    @Environment(Notch.self) private var notch

    var body: some View {
        HStack {
            switch content {
            case .chat, .job:
                Spacer(minLength: 0)
                SettingsButton { notch.showSettingsInWindow() }
            case .settings:
                BackButton { notch.leaveSettingsInWindow() }
                Spacer(minLength: 0)
            }
        }
        .padding(.horizontal, 12)
        .frame(height: 32)
    }
}

private struct WindowChat: View {
    @Environment(Notch.self) private var notch
    @Environment(Conversation.self) private var conversation

    var body: some View {
        VStack(spacing: 0) {
            ModelBuildSection()
            ChatView(jumpsToNewest: true, place: .window, shownMessage: shownMessage)
            VStack(alignment: .leading, spacing: 0) {
                WaitingFilesRow()
                HStack(spacing: 8) {
                    HoldToTalkHint()
                    AskRow(place: .window)
                }
            }
            .padding(12)
        }
        .modifier(FileDropArea(place: .window))
    }

    private var shownMessage: ChatMessage.ID? {
        guard let message = notch.messageToShow, message.chatID == conversation.currentChatID else { return nil }
        return message.messageID
    }
}

private struct HoldToTalkHint: View {
    @Environment(UmiSettings.self) private var settings

    var body: some View {
        Text("Hold \(settings.keys.talk.title.lowercased()) to talk")
            .font(.system(size: 13))
            .foregroundStyle(.white.opacity(0.6))
            .lineLimit(1)
            .padding(.horizontal, 16)
            .frame(height: AskRow.fieldHeight)
            .background(.white.opacity(0.1), in: Capsule())
            .fixedSize()
    }
}
