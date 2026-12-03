import SwiftUI

struct ShortcutsPage: View {
    @Environment(UmiSettings.self) private var settings

    var body: some View {
        @Bindable var keys = settings.keys
        SettingsPageLayout(page: .shortcuts) {
            SettingsGroup {
                SettingsRow(title: "Talk (hold)", detail: nil) {
                    Picker("Talk (hold)", selection: $keys.talk) {
                        ForEach(keys.talkChoices, id: \.self) { key in
                            Text(key.title).tag(key)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .fixedSize()
                }
                SettingsRow(title: "Type (press twice)", detail: nil) {
                    Picker("Type (press twice)", selection: $keys.typing) {
                        ForEach(keys.typingChoices, id: \.self) { key in
                            Text(key.title).tag(key)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .fixedSize()
                }
            }
            Text("One key cannot do both, so a key the other list uses is not offered here.")
                .font(.system(size: 11))
                .foregroundStyle(.white.opacity(0.5))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 12)
        }
    }
}
