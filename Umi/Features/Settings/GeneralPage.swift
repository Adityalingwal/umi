import SwiftUI

struct GeneralPage: View {
    @Environment(UmiSettings.self) private var settings
    @Environment(Conversation.self) private var conversation

    var body: some View {
        @Bindable var nextSteps = conversation.nextStepSwitch
        SettingsPageLayout(page: .general) {
            SettingsGroup {
                SettingsRow(title: "Suggest next steps", detail: "Questions to ask next show under the answer.") {
                    Toggle("Suggest next steps", isOn: $nextSteps.isOn)
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .onChange(of: nextSteps.isOn) { settings.nextStepsSwitched(isOn: nextSteps.isOn) }
                }
                DeleteAllChatsRow()
                SettingsRow(title: "Version", detail: nil) {
                    Text(settings.version)
                        .font(.system(size: 13))
                        .foregroundStyle(.white.opacity(0.55))
                        .textSelection(.enabled)
                }
                SettingsRow(title: "Quit Umi", detail: nil) {
                    RowButton(title: "Quit", label: "Quit Umi", action: settings.quit)
                }
            }
        }
    }
}
