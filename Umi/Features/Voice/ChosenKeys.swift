import Foundation
import Observation
import OSLog

@Observable
final class ChosenKeys {
    private static let talkName = "talkKey"
    private static let typingName = "typingKey"
    private static let modifierName = "modifier"

    var talk: TalkKey {
        didSet { talkChanged(from: oldValue) }
    }

    var typing: ModifierKey {
        didSet { typingChanged(from: oldValue) }
    }

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Umi", category: "Voice")

    // What the other list leaves free, so the two never name the same key.
    var talkChoices: [TalkKey] {
        TalkKey.choices.filter { $0.modifier != typing }
    }

    var typingChoices: [ModifierKey] {
        ModifierKey.allCases.filter { $0 != talk.modifier }
    }

    init(defaults: UserDefaults) {
        self.defaults = defaults
        let talk = defaults.dictionary(forKey: Self.talkName).flatMap(TalkKey.init(saved:)) ?? .leftOption
        var typing = defaults.dictionary(forKey: Self.typingName)
            .flatMap { $0[Self.modifierName] as? String }
            .flatMap(ModifierKey.init(rawValue:)) ?? .command
        if typing == talk.modifier {
            typing = ModifierKey.allCases.first { $0 != talk.modifier } ?? .control
        }
        self.talk = talk
        self.typing = typing
    }

    private func talkChanged(from old: TalkKey) {
        guard talk != old else { return }
        defaults.set(talk.saved, forKey: Self.talkName)
        logger.notice("The talk key is now \(self.talk.title, privacy: .public)")
    }

    private func typingChanged(from old: ModifierKey) {
        guard typing != old else { return }
        defaults.set([Self.modifierName: typing.rawValue], forKey: Self.typingName)
        logger.notice("The typing key is now \(self.typing.title, privacy: .public)")
    }
}
