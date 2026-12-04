import SwiftUI

// The running job, or the last finished one until a new one starts, sits above the chat.
struct JobSection: View {
    let showReport: (UUID) -> Void
    @Environment(Jobs.self) private var jobs

    var body: some View {
        if let job = jobs.shown {
            VStack(alignment: .leading, spacing: 6) {
                // The line keeps its room when the job ends, so the card does not move under a click on Stop.
                Text("1 job working")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.white.opacity(0.55))
                    .padding(.leading, 4)
                    .opacity(job.isWorking ? 1 : 0)
                    .accessibilityHidden(!job.isWorking)
                JobCard(job: job, showReport: showReport, open: { file in
                    Task { await jobs.open(fileNamed: file.name, of: job.id) }
                }, stop: {
                    jobs.stop(job.id)
                }, tryAgain: {
                    Task { await jobs.tryAgain(job.id) }
                })
            }
            .padding(.horizontal, 12)
            .padding(.top, 2)
            .padding(.bottom, 8)
            .transition(.opacity)
            .animation(.easeOut(duration: 0.2), value: job)
            .task(id: job.state) {
                await jobs.refreshFiles(of: job.id)
            }
        }
    }
}
