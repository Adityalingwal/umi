import SwiftUI

enum SettingsPage: CaseIterable, Identifiable {
    case permissions
    case brain
    case shortcuts
    case microphone
    case memory
    case general

    var id: Self { self }

    var title: String {
        switch self {
        case .permissions: "Permissions"
        case .brain: "Brain"
        case .shortcuts: "Shortcuts"
        case .microphone: "Microphone"
        case .memory: "Memory"
        case .general: "General"
        }
    }

    var line: String {
        switch self {
        case .permissions: "What Umi may use on this Mac."
        case .brain: "Who answers your questions."
        case .shortcuts: "The keys that talk to Umi and open typing."
        case .microphone: "Which microphone Umi listens with."
        case .memory: "What Umi remembers about you, on this Mac only."
        case .general: "Your chat and this copy of Umi."
        }
    }

    var symbol: String {
        switch self {
        case .permissions: "hand.raised.fill"
        case .brain: "sparkles"
        case .shortcuts: "keyboard.fill"
        case .microphone: "mic.fill"
        case .memory: "brain.head.profile"
        case .general: "gearshape.fill"
        }
    }

    var color: Color {
        switch self {
        case .permissions: .blue
        case .brain: .purple
        case .shortcuts: .orange
        case .microphone: .pink
        case .memory: .teal
        case .general: .gray
        }
    }
}
