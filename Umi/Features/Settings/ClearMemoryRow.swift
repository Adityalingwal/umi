import SwiftUI

// Every note and every offer not kept goes. It asks first.
struct ClearMemoryRow: View {
    @Environment(UmiSettings.self) private var settings
    @State private var isAsking = false

    var body: some View {
        SettingsRow(title: "Clear all", detail: "Delete every note and every offer not kept.") {
            RowButton(title: "Clear all…", label: "Clear all notes") {
                isAsking = true
            }
        }
        .alert("Clear all notes and offers not kept?", isPresented: $isAsking) {
            Button("Clear all", role: .destructive) {
                settings.memory.clearAll()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Every note and every offer not kept is deleted from this Mac. Chats stay as they are. No undo.")
        }
    }
}
