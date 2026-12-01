import Foundation
import Observation

// The "Suggest next steps" switch in Settings: on unless the user turned it off, kept across a quit.
@Observable
final class NextStepSwitch {
    private static let key = "suggestNextSteps"

    var isOn: Bool {
        didSet {
            defaults.set(isOn, forKey: Self.key)
        }
    }

    @ObservationIgnored private let defaults: UserDefaults

    init(defaults: UserDefaults) {
        self.defaults = defaults
        isOn = defaults.object(forKey: Self.key) as? Bool ?? true
    }
}
