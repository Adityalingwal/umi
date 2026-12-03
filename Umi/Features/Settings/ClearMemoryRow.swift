import SwiftUI

// Every note goes. It asks first.
struct ClearMemoryRow: View {
    @Environment(UmiSettings.self) private var settings
    @State private var isAsking = false

    var body: some View {
        SettingsRow(title: "Clear all", detail: "Delete every note.") {
            RowButton(title: "Clear all…", label: "Clear all notes") {
                isAsking = true
            }
        }
        .alert("Clear all notes?", isPresented: $isAsking) {
            Button("Clear all", role: .destructive) {
                settings.memory.clearAll()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Every note is deleted from this Mac. Chats stay as they are. No undo.")
        }
    }
}
