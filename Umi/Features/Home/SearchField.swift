import SwiftUI

// The search box at the top of the left column. Esc empties it, and so does its "x"; Command+F gives it the focus.
struct SearchField: View {
    @Environment(ChatSearch.self) private var search
    @Environment(Conversation.self) private var conversation
    @FocusState private var isFocused: Bool

    var body: some View {
        @Bindable var search = search
        HStack(spacing: 5) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.white.opacity(0.45))
                .accessibilityHidden(true)
            TextField("Search", text: $search.text, prompt: Text("Search").foregroundStyle(.white.opacity(0.4)))
                .textFieldStyle(.plain)
                .font(.system(size: 13))
                .foregroundStyle(.white)
                .focused($isFocused)
                .onKeyPress(.escape) {
                    search.clear()
                    return .handled
                }
                .accessibilityLabel("Search chats")
            if !search.text.isEmpty {
                ClearButton { search.clear() }
                    .transition(.opacity)
            }
        }
        .padding(.horizontal, 8)
        .frame(height: 28)
        .background(
            .white.opacity(isFocused ? 0.12 : 0.07),
            in: RoundedRectangle(cornerRadius: 8, style: .continuous)
        )
        .animation(.easeOut(duration: 0.12), value: isFocused)
        .animation(.easeOut(duration: 0.12), value: search.text.isEmpty)
        // Here, so a keystroke redraws only the box before it searches, never the whole column.
        .task(id: search.text) {
            await search.findResults()
        }
        .onChange(of: isFocused) {
            search.fieldFocusChanged(isFocused)
        }
        // A deletion empties the box, so no deleted chat's name or line stays, and a search still running is dropped.
        .onChange(of: conversation.searching.deletionCount) {
            search.clear()
        }
        .onChange(of: search.isFieldWanted, initial: true) {
            guard search.isFieldWanted else { return }
            isFocused = true
            search.fieldTookFocus()
        }
    }
}

private struct ClearButton: View {
    let clear: () -> Void

    var body: some View {
        Button(action: clear) {
            Image(systemName: "xmark.circle.fill")
                .font(.system(size: 11))
                .foregroundStyle(.white.opacity(0.45))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("Clear the search")
        .accessibilityLabel("Clear the search")
    }
}
