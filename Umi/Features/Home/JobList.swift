import SwiftUI

// The "Jobs" part of the left column: every job, saved ones included, newest first, with its state.
struct JobList: View {
    @Environment(Notch.self) private var notch
    @Environment(Jobs.self) private var jobs

    var body: some View {
        ColumnHeader(title: "Jobs")
        if jobs.all.isEmpty {
            ColumnEmptyLine(text: "No jobs yet")
        } else {
            ForEach(jobs.all) { job in
                ColumnRow(isSelected: notch.windowContent == .job(job.id), help: job.name) {
                    notch.showJobInWindow(job.id)
                } content: {
                    JobRowLabel(job: job)
                }
                .accessibilityLabel(job.name)
                .accessibilityValue(JobRowLabel.word(for: job.state))
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
    }
}

private struct JobRowLabel: View {
    let job: Job

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(job.name)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.white.opacity(0.9))
                .lineLimit(1)
                .truncationMode(.tail)
            Text(Self.word(for: job.state))
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Self.tint(for: job.state))
                .contentTransition(.opacity)
        }
        .animation(.easeOut(duration: 0.2), value: Self.word(for: job.state))
    }

    static func word(for state: Job.State) -> String {
        switch state {
        case .working: "working"
        case .waitingForInternet: "waiting for the internet"
        case .done: "done"
        case .stopped: "stopped"
        case .failed: "did not finish"
        }
    }

    private static func tint(for state: Job.State) -> Color {
        switch state {
        case .working: .green.opacity(0.9)
        case .waitingForInternet, .done, .stopped: .white.opacity(0.45)
        case .failed: .orange.opacity(0.9)
        }
    }
}
