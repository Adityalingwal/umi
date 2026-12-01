import SwiftUI

// The window's left column: the search box and "+" for a new chat; below them the chats by day, then the jobs, or,
// while the box holds a word, what the search found.
struct WindowColumn: View {
    static let width = 200.0

    @Environment(Conversation.self) private var conversation
    @Environment(Jobs.self) private var jobs
    @Environment(ChatSearch.self) private var search

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 4) {
                SearchField()
                NewChatButton()
            }
            .padding(.bottom, 4)
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 2) {
                    switch search.state {
                    case .off:
                        ChatList()
                        JobList()
                    case .found(let results):
                        SearchResultList(results: results)
                    case .failed:
                        ColumnEmptyLine(text: "Search could not run")
                            .padding(.top, 8)
                    }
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
        .task(id: search.text) {
            await search.findResults()
        }
    }
}

// Lit while the current chat is the empty one it made, so a second click makes no second empty chat.
private struct NewChatButton: View {
    private static let size = 28.0

    @Environment(Notch.self) private var notch
    @Environment(Conversation.self) private var conversation
    @State private var isHovered = false

    var body: some View {
        let isLit = notch.windowContent == .chat && conversation.messages.isEmpty
        Button {
            notch.startNewChat(in: conversation, from: .window)
        } label: {
            Image(systemName: "plus")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white.opacity(0.9))
                .frame(width: Self.size, height: Self.size)
                .background(
                    .white.opacity(isLit ? 0.12 : (isHovered ? 0.06 : 0)),
                    in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                )
                .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .animation(.easeOut(duration: 0.12), value: isHovered)
        .animation(.easeOut(duration: 0.12), value: isLit)
        .help("New chat (⌘N)")
        .accessibilityLabel("New chat")
        .accessibilityAddTraits(isLit ? .isSelected : [])
    }
}
