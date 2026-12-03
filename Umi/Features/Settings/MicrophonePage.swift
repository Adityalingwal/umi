import AVFoundation
import SwiftUI

struct MicrophonePage: View {
    @Environment(UmiSettings.self) private var settings

    var body: some View {
        let microphone = settings.microphone
        SettingsPageLayout(page: .microphone) {
            SettingsGroup {
                MicrophoneOptionRow(
                    title: "System default", detail: "Follows the Mac's own setting.", isChosen: microphone.saved == nil
                ) {
                    microphone.choose(nil)
                }
                ForEach(microphone.devices) { device in
                    MicrophoneOptionRow(title: device.name, detail: nil, isChosen: microphone.saved?.id == device.id) {
                        microphone.choose(device)
                    }
                }
                if let missing = microphone.missingChoice {
                    MicrophoneOptionRow(title: missing.name, detail: "Not connected", isChosen: true) {}
                }
            }
            Text("A new choice is used from your next hold.")
                .font(.system(size: 11))
                .foregroundStyle(.white.opacity(0.5))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 12)
        }
        // The list is read each time the page opens, and again while it stays open.
        .task {
            microphone.refresh()
        }
        .task {
            for await _ in NotificationCenter.default.notifications(named: AVCaptureDevice.wasConnectedNotification) {
                microphone.refresh()
            }
        }
        .task {
            let center = NotificationCenter.default
            for await _ in center.notifications(named: AVCaptureDevice.wasDisconnectedNotification) {
                microphone.refresh()
            }
        }
    }
}

private struct MicrophoneOptionRow: View {
    let title: String
    let detail: String?
    let isChosen: Bool
    let choose: () -> Void

    var body: some View {
        Button(action: choose) {
            SettingsRow(title: title, detail: detail) {
                Image(systemName: "checkmark")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(.white)
                    .opacity(isChosen ? 1 : 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityValue(isChosen ? "Chosen" : "Not chosen")
        .animation(.easeOut(duration: 0.12), value: isChosen)
    }
}
