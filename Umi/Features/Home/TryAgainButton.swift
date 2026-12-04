import SwiftUI

// On the card of a job that did not finish; it carries the job on from where it stopped.
struct TryAgainButton: View {
    let tryAgain: () -> Void
    @Environment(Jobs.self) private var jobs

    var body: some View {
        Button(action: tryAgain) {
            HStack(spacing: 4) {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 9, weight: .bold))
                Text("Try again")
                    .font(.system(size: 11, weight: .semibold))
            }
            .foregroundStyle(.white.opacity(0.9))
            .padding(.horizontal, 9)
            .frame(height: 22)
            .background(.white.opacity(0.12), in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .disabled(jobs.hasRunningJob)
        .opacity(jobs.hasRunningJob ? 0.4 : 1)
        .help(jobs.hasRunningJob ? "Another job is running" : "Carry the job on from where it stopped")
        .accessibilityLabel("Try again")
    }
}
