import SwiftUI

// What the search found, newest activity first: each chat's name and its best matching line, the words marked. A click
// opens the chat at that line. With nothing found, the column says so plainly.
struct SearchResultList: View {
    let results: ChatSearchResults

    var body: some View {
        if results.shown.isEmpty {
            NoResults()
        } else {
            ColumnHeader(title: header)
            ForEach(results.shown) { result in
                SearchResultRow(result: result)
            }
        }
    }

    private var header: String {
        let found = results.foundCount
        let chats = found == 1 ? "1 chat" : "\(found) chats"
        return found > results.shown.count ? "\(results.shown.count) newest of \(chats)" : chats
    }
}

private struct SearchResultRow: View {
    let result: ChatSearchResult
    @Environment(Notch.self) private var notch
    @Environment(Conversation.self) private var conversation

    var body: some View {
        ColumnRow(isSelected: isShown, help: result.chat.name) {
            Task { await notch.openChat(result.chat.id, of: conversation, at: result.line?.messageID) }
        } content: {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(MarkedLine.attributed(result.name, plain: .white.opacity(0.9), match: .white))
                        .font(.system(size: 13, weight: .medium))
                        .lineLimit(1)
                        .truncationMode(.tail)
                    if isArchived {
                        ArchivedLabel()
                    }
                }
                if let line = result.line {
                    Text(MarkedLine.attributed(line.text, plain: .white.opacity(0.5), match: .white))
                        .font(.system(size: 12))
                        .lineLimit(2)
                        .truncationMode(.tail)
                }
            }
        }
        .accessibilityLabel(isArchived ? "\(result.chat.name), archived" : result.chat.name)
        .accessibilityValue(result.line?.text.plain ?? "")
    }

    private var isShown: Bool {
        notch.windowContent == .chat && conversation.currentChatID == result.chat.id
    }

    private var isArchived: Bool {
        conversation.searching.isArchived(result.chat.id)
    }
}

private struct ArchivedLabel: View {
    var body: some View {
        Text("Archived")
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(.white.opacity(0.6))
            .padding(.horizontal, 5)
            .padding(.vertical, 1)
            .background(.white.opacity(0.1), in: Capsule())
            .fixedSize()
            .accessibilityHidden(true)
    }
}

private struct NoResults: View {
    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 18, weight: .medium))
                .foregroundStyle(.white.opacity(0.3))
            Text("No results")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.white.opacity(0.7))
            Text("No chat holds these words.")
                .font(.system(size: 12))
                .foregroundStyle(.white.opacity(0.4))
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 28)
        .transition(.opacity)
        .accessibilityElement(children: .combine)
    }
}

// The words the search matched stand out in full white and bold.
private enum MarkedLine {
    static func attributed(_ text: MarkedText, plain: Color, match: Color) -> AttributedString {
        var attributed = AttributedString()
        for part in text.parts {
            var piece = AttributedString(part.text)
            piece.foregroundColor = part.isMatch ? match : plain
            if part.isMatch {
                piece.inlinePresentationIntent = .stronglyEmphasized
            }
            attributed += piece
        }
        return attributed
    }
}
