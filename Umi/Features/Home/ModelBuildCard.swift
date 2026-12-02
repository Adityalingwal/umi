import SwiftUI

// A 3D model being built in the background, as a job's card shows a job: its title, a Stop control while it builds,
// and once it ends how it ended.
struct ModelBuildCard: View {
    let build: ModelBuild
    let stop: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text(build.title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                Spacer(minLength: 0)
                if build.isBuilding {
                    JobStopButton(help: "Stop the 3D model", stop: stop)
                }
            }
            if let outcome = ModelBuildOutcome(build.state) {
                ModelBuildEnd(outcome: outcome)
            } else {
                ModelBuildWork()
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

private struct ModelBuildWork: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Building the 3D model")
                .font(.system(size: 12))
                .foregroundStyle(.white.opacity(0.6))
            ProgressView()
                .progressViewStyle(.linear)
                .controlSize(.mini)
                .tint(.green)
        }
    }
}

private struct ModelBuildEnd: View {
    let outcome: ModelBuildOutcome

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Label(outcome.title, systemImage: outcome.symbol)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(outcome.tint)
            Text(outcome.line)
                .font(.system(size: 12))
                .foregroundStyle(.white.opacity(0.85))
                .lineLimit(3)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

// How an ended build reads on its card, the same words a job's card uses for the same endings.
private struct ModelBuildOutcome {
    let title: String
    let symbol: String
    let tint: Color
    let line: String

    init?(_ state: ModelBuild.State) {
        switch state {
        case .building:
            return nil
        case .ready:
            self.init(
                title: "Done", symbol: "checkmark.circle.fill", tint: .green,
                line: "The 3D model is ready and was shown on the board."
            )
        case .stopped:
            self.init(
                title: "Stopped", symbol: "stop.circle.fill", tint: .white.opacity(0.7),
                line: "You stopped this 3D model."
            )
        case .didNotFinish:
            self.init(
                title: "Didn't finish", symbol: "exclamationmark.circle.fill", tint: .orange,
                line: "The 3D model could not be made."
            )
        }
    }

    private init(title: String, symbol: String, tint: Color, line: String) {
        self.title = title
        self.symbol = symbol
        self.tint = tint
        self.line = line
    }
}
