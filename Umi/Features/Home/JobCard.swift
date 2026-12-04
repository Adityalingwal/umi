import SwiftUI

struct JobCard: View {
    let job: Job
    let showReport: (UUID) -> Void
    let open: (JobFile) -> Void
    let stop: () -> Void
    let tryAgain: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text(job.name)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                Spacer(minLength: 0)
                if job.isRunning {
                    JobStopButton(stop: stop)
                }
            }
            if job.state == .waitingForInternet {
                JobWaiting(job: job)
            } else if let outcome = JobOutcome(job.state) {
                JobEnd(
                    outcome: outcome,
                    canTryAgain: job.canTryAgain,
                    showReport: { showReport(job.id) },
                    tryAgain: tryAgain
                )
            } else {
                JobWork(job: job)
            }
            // The same list while the job works as once it ends: the files in its folder as they appear.
            if !job.files.isEmpty {
                JobFileList(files: job.files, open: open)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

private struct JobWork: View {
    let job: Job

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if job.steps.isEmpty {
                Text("Planning the steps")
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.6))
            } else {
                JobChecklist(steps: job.steps, current: job.currentStepIndex)
            }
            JobProgress(job: job)
        }
    }
}

// A long checklist scrolls inside the card, so the chat below keeps its room; the current step stays in view.
private struct JobChecklist: View {
    private static let visibleRows = 6
    private static let rowHeight = 17.0

    let steps: [JobStep]
    let current: Int?

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
                        JobStepRow(step: step, isCurrent: index == current)
                            .id(index)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollIndicators(.never)
            .frame(height: Double(min(steps.count, Self.visibleRows)) * (Self.rowHeight + 2))
            .onChange(of: current, initial: true) { _, current in
                guard let current else { return }
                withAnimation(.easeOut(duration: 0.2)) {
                    proxy.scrollTo(current, anchor: .center)
                }
            }
        }
    }
}

// Calm text and no error colour: nothing is wrong, the job only waits for the internet.
private struct JobWaiting: View {
    let job: Job

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 4) {
                Label("Waiting for the internet", systemImage: "wifi.slash")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.7))
                Text("It carries on by itself when the internet is back.")
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.6))
            }
            if !job.steps.isEmpty {
                JobChecklist(steps: job.steps, current: job.currentStepIndex)
            }
        }
    }
}

private struct JobEnd: View {
    let outcome: JobOutcome
    let canTryAgain: Bool
    let showReport: () -> Void
    let tryAgain: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Label(outcome.title, systemImage: outcome.symbol)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(outcome.tint)
                Spacer(minLength: 0)
                if outcome.hasReport {
                    FullReportButton(show: showReport)
                }
                if canTryAgain {
                    TryAgainButton(tryAgain: tryAgain)
                }
            }
            Text(outcome.line)
                .font(.system(size: 12))
                .foregroundStyle(.white.opacity(0.85))
                .lineLimit(3)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
