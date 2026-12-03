import SwiftUI

struct MemoryPage: View {
    @Environment(UmiSettings.self) private var settings

    var body: some View {
        @Bindable var memory = settings.memory
        SettingsPageLayout(page: .memory) {
            SettingsGroup {
                SettingsRow(title: "Remember things", detail: "Off: nothing is saved or used, and the notes stay.") {
                    Toggle("Remember things", isOn: $memory.isOn)
                        .labelsHidden()
                        .toggleStyle(.switch)
                }
            }
            if let problem = memory.problem {
                Text(problem)
                    .font(.system(size: 12))
                    .foregroundStyle(.orange)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 12)
            }
            MemoryFullness(used: memory.usedCharacters, limit: MemoryLimit.characters)
            if memory.notes.isEmpty {
                Text("Nothing is remembered yet. Say or type \"remember that ...\".")
                    .font(.system(size: 13))
                    .foregroundStyle(.white.opacity(0.5))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 12)
            } else {
                SettingsGroup {
                    ForEach(memory.notes) { note in
                        MemoryNoteRow(note: note)
                    }
                }
                SettingsGroup {
                    ClearMemoryRow()
                }
            }
        }
        .animation(.easeOut(duration: 0.15), value: memory.notes)
    }
}
