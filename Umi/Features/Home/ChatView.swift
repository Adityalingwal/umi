import SwiftUI

struct ChatView: View {
    private static let newestID = "newest"
    private static let awayFromNewest = 40.0

    let jumpsToNewest: Bool
    let place: AskPlace
    // Only the window's chat shows a search result's message.
    let shownMessage: ChatMessage.ID?
    @Environment(Notch.self) private var notch
    @Environment(Conversation.self) private var conversation
    @State private var isAwayFromNewest = false
    @State private var litMessage: ChatMessage.ID?

    var body: some View {
        if conversation.messages.isEmpty {
            Text("No messages yet")
                .font(.system(size: 13))
                .foregroundStyle(.white.opacity(0.5))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(spacing: 6) {
                        ForEach(ChatGroup.groups(of: conversation.messages)) { group in
                            ChatGroupView(group: group, litMessage: litMessage)
                        }
                        if !conversation.nextSteps.isEmpty {
                            NextStepList(questions: conversation.nextSteps, place: place)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    Color.clear
                        .frame(height: 0)
                        .id(Self.newestID)
                }
                .scrollIndicators(.never)
                .defaultScrollAnchor(.bottom)
                .defaultScrollAnchor(.bottom, for: .sizeChanges)
                .textSelection(.enabled)
                .onScrollGeometryChange(for: Bool.self) { geometry in
                    geometry.contentSize.height - geometry.visibleRect.maxY > Self.awayFromNewest
                } action: { _, isAway in
                    isAwayFromNewest = isAway
                }
                .overlay(alignment: .bottomTrailing) {
                    if jumpsToNewest, isAwayFromNewest {
                        JumpToNewestButton {
                            withAnimation(.easeOut(duration: 0.25)) {
                                proxy.scrollTo(Self.newestID, anchor: .bottom)
                            }
                        }
                        .padding(12)
                        .transition(.opacity)
                    }
                }
                .animation(.easeOut(duration: 0.15), value: isAwayFromNewest)
                .animation(.easeOut(duration: 0.2), value: conversation.nextSteps)
                .task(id: shownMessage) {
                    guard let shownMessage else { return }
                    show(shownMessage, with: proxy)
                }
                .task(id: litMessage) {
                    guard litMessage != nil else { return }
                    try? await Task.sleep(for: .seconds(1.6))
                    guard !Task.isCancelled else { return }
                    withAnimation(.easeOut(duration: 0.6)) { litMessage = nil }
                }
            }
            .id(conversation.currentChatID)
        }
    }
}

extension ChatView {
    // Brought to the middle and lit, once; the window's chat may open on another message later.
    private func show(_ messageID: ChatMessage.ID, with proxy: ScrollViewProxy) {
        notch.messageShown()
        guard conversation.messages.contains(where: { $0.id == messageID }) else { return }
        withAnimation(.easeOut(duration: 0.3)) {
            proxy.scrollTo(MessagePlace(messageID: messageID), anchor: .center)
        }
        litMessage = messageID
    }
}

private struct JumpToNewestButton: View {
    let jump: () -> Void

    var body: some View {
        Button(action: jump) {
            Image(systemName: "arrow.down")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(.white.opacity(0.9))
                .frame(width: 28, height: 28)
                .background(Color(white: 0.25), in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help("Jump to the newest message")
        .accessibilityLabel("Jump to the newest message")
    }
}
