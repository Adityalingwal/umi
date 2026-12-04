import Foundation

final class NotchDoneTimer {
    private static let duration = Duration.seconds(3)
    private var task: Task<Void, Never>?

    func start(then action: @escaping () -> Void) {
        task?.cancel()
        task = Task {
            try? await Task.sleep(for: Self.duration)
            guard !Task.isCancelled else { return }
            action()
        }
    }

    func cancel() {
        task?.cancel()
        task = nil
    }
}
