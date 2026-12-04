// Gives up on a Codex turn that stays silent after its question was sent. Only the start is watched: an answer that
// has begun may take long (web lookups, drawings).
final class CodexStartWatch {
    // Codex's first event comes within a second or two; this leaves room for a slow start and is short enough that
    // the new thread, and then Claude, answer soon.
    static let limit = Duration.seconds(15)

    private(set) var hasFired = false
    private var timer: Task<Void, Never>?

    init(limit: Duration = CodexStartWatch.limit, onFire: @escaping () -> Void) {
        timer = Task { [weak self] in
            try? await Task.sleep(for: limit)
            guard !Task.isCancelled else { return }
            self?.hasFired = true
            onFire()
        }
    }

    func settle() {
        timer?.cancel()
    }
}
