import Observation

// One short line under the notch, which folds away by itself after a few seconds.
@Observable
final class UnderNotchLine {
    private static let duration = Duration.seconds(6)

    private(set) var text: String?
    @ObservationIgnored private var folding: Task<Void, Never>?

    func show(_ text: String, whenFolded: @escaping () -> Void) {
        self.text = text
        folding?.cancel()
        folding = Task { [weak self] in
            try? await Task.sleep(for: Self.duration)
            guard !Task.isCancelled, self?.text != nil else { return }
            self?.fold()
            whenFolded()
        }
    }

    func fold() {
        folding?.cancel()
        text = nil
    }
}
