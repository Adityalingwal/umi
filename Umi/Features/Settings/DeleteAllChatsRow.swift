import SwiftUI

// Every chat goes, with a set-aside store; the jobs stay. It asks first.
struct DeleteAllChatsRow: View {
    @Environment(UmiSettings.self) private var settings
    @State private var isAsking = false
    @State private var isDeleted = false

    var body: some View {
        SettingsRow(title: "Delete all chats", detail: isDeleted ? "Every chat was deleted." : nil) {
            RowButton(title: "Delete…", label: "Delete all chats") {
                isAsking = true
            }
        }
        .animation(.easeOut(duration: 0.15), value: isDeleted)
        .alert("Delete all chats?", isPresented: $isAsking) {
            Button("Delete", role: .destructive) {
                settings.deleteAllChats()
                isDeleted = true
            }
            Button("Cancel", role: .cancel) {
                settings.deleteAllChatsCancelled()
            }
        } message: {
            Text("Every chat, with its messages and pictures, is deleted from this Mac. Jobs stay. No undo.")
        }
    }
}
