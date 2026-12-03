import AppKit
import Carbon.HIToolbox
import IOKit.hidsystem

struct TalkKey: Equatable, Hashable, Sendable {
    static let leftOption = TalkKey(
        keyCode: UInt16(kVK_Option), modifier: .option, side: .left, deviceBit: UInt(NX_DEVICELALTKEYMASK)
    )
    static let rightOption = TalkKey(
        keyCode: UInt16(kVK_RightOption), modifier: .option, side: .right, deviceBit: UInt(NX_DEVICERALTKEYMASK)
    )
    static let rightCommand = TalkKey(
        keyCode: UInt16(kVK_RightCommand), modifier: .command, side: .right, deviceBit: UInt(NX_DEVICERCMDKEYMASK)
    )

    static let choices = [leftOption, rightOption, rightCommand]

    let keyCode: UInt16
    let modifier: ModifierKey
    let side: KeySide
    let deviceBit: UInt

    var title: String {
        "\(side.title) \(modifier.title)"
    }

    // The bit of the same modifier's key on the other side of the keyboard.
    var otherSideBit: UInt {
        switch (modifier, side) {
        case (.option, .left): UInt(NX_DEVICERALTKEYMASK)
        case (.option, .right): UInt(NX_DEVICELALTKEYMASK)
        case (.command, .left): UInt(NX_DEVICERCMDKEYMASK)
        case (.command, .right): UInt(NX_DEVICELCMDKEYMASK)
        case (.control, .left): UInt(NX_DEVICERCTLKEYMASK)
        case (.control, .right): UInt(NX_DEVICELCTLKEYMASK)
        }
    }

    private init(keyCode: UInt16, modifier: ModifierKey, side: KeySide, deviceBit: UInt) {
        self.keyCode = keyCode
        self.modifier = modifier
        self.side = side
        self.deviceBit = deviceBit
    }

    // A saved key is taken only when its code, modifier and side name one of the keys offered.
    init?(saved: [String: Any]) {
        guard let code = saved[Self.codeName] as? Int,
              let name = saved[Self.modifierName] as? String,
              let side = saved[Self.sideName] as? String,
              let found = Self.choices.first(where: {
                  $0.keyCode == code && $0.modifier.rawValue == name && $0.side.rawValue == side
              }) else {
            return nil
        }
        self = found
    }

    var saved: [String: Any] {
        [Self.codeName: Int(keyCode), Self.modifierName: modifier.rawValue, Self.sideName: side.rawValue]
    }

    private static let codeName = "keyCode"
    private static let modifierName = "modifier"
    private static let sideName = "side"
}

enum KeySide: String, Sendable {
    case left
    case right

    var title: String {
        switch self {
        case .left: "Left"
        case .right: "Right"
        }
    }
}
