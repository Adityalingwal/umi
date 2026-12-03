import AppKit
import Carbon.HIToolbox

enum ModifierKey: String, CaseIterable, Sendable {
    case command
    case option
    case control

    var title: String {
        switch self {
        case .command: "Command"
        case .option: "Option"
        case .control: "Control"
        }
    }

    var flag: NSEvent.ModifierFlags {
        switch self {
        case .command: .command
        case .option: .option
        case .control: .control
        }
    }

    var keyCodes: Set<UInt16> {
        switch self {
        case .command: [UInt16(kVK_Command), UInt16(kVK_RightCommand)]
        case .option: [UInt16(kVK_Option), UInt16(kVK_RightOption)]
        case .control: [UInt16(kVK_Control), UInt16(kVK_RightControl)]
        }
    }
}
