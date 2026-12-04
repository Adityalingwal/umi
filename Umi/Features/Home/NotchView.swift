import SwiftUI

struct NotchView: View {
    private static let motion = Animation.easeOut(duration: 0.2)

    let notchHeight: CGFloat
    let openWindow: () -> Void
    let toggleSettings: () -> Void
    let showReport: (UUID) -> Void
    @Environment(Notch.self) private var notch
    @Environment(Jobs.self) private var jobs
    @Environment(UnderNotchLine.self) private var underLine
    @Environment(MemoryOffers.self) private var offers

    var body: some View {
        let word = NotchWord.atRest(isWorking: jobs.isWorking, ended: notch.endedWord)
        let isLow = notch.isOpen || offers.card != nil || notch.banner != nil || underLine.text != nil
        let shape = NotchShape(
            shoulder: NotchPlace.shoulder,
            bottomRadius: isLow ? NotchPlace.openBottomRadius : NotchPlace.restBottomRadius
        )
        ZStack(alignment: .top) {
            Color.black
            if notch.isOpen {
                DottedPattern()
                VStack(spacing: 0) {
                    PanelTopRow(height: notchHeight, content: notch.panelContent, toggle: toggleSettings)
                    PanelContent(content: notch.panelContent, openWindow: openWindow, showReport: showReport)
                }
                .padding(.horizontal, NotchPlace.shoulder)
                .transition(.opacity)
            } else if let card = offers.card {
                MemoryOfferCard(
                    question: card.offer.question,
                    notchHeight: notchHeight,
                    accept: offers.accept,
                    refuse: offers.refuse
                )
                .id(card.id)
                .transition(.opacity)
            } else if let banner = notch.banner {
                JobBanner(job: banner, notchHeight: notchHeight, showReport: showReport)
                    .transition(.opacity)
            } else if let line = underLine.text {
                NotchLine(text: line, notchHeight: notchHeight)
                    .transition(.opacity)
            } else if let word {
                NotchWordView(word: word, height: notchHeight)
                    .transition(.opacity)
            }
        }
        .clipShape(shape)
        .animation(Self.motion, value: notch.isOpen)
        .animation(Self.motion, value: offers.card?.id)
        .animation(Self.motion, value: notch.banner?.id)
        .animation(Self.motion, value: underLine.text)
        .animation(Self.motion, value: word)
    }
}

// The row beside the hardware notch keeps the chat's width, so its button stays put while the panel widens.
private struct PanelTopRow: View {
    let height: CGFloat
    let content: PanelPage
    let toggle: () -> Void

    var body: some View {
        HStack {
            Spacer(minLength: 0)
            switch content {
            case .chat: SettingsButton(open: toggle)
            case .settings, .report: BackButton(back: toggle)
            }
        }
        .padding(.trailing, 12)
        .frame(width: NotchPlace.chatSize.width, height: height)
        .frame(maxWidth: .infinity)
    }
}

private struct PanelContent: View {
    let content: PanelPage
    let openWindow: () -> Void
    let showReport: (UUID) -> Void
    @Environment(MemoryOffers.self) private var offers

    var body: some View {
        Group {
            switch content {
            case .chat:
                VStack(spacing: 0) {
                    JobSection(showReport: showReport)
                    ModelBuildSection()
                    ChatView(jumpsToNewest: false, place: .panel, shownMessage: nil)
                        .clipped()
                    if let card = offers.card {
                        MemoryOfferRow(question: card.offer.question, accept: offers.accept, refuse: offers.refuse)
                            .id(card.id)
                            .transition(.opacity)
                    }
                    VStack(alignment: .leading, spacing: 0) {
                        WaitingFilesRow()
                        HStack(spacing: 8) {
                            AskRow(place: .panel)
                            OpenWindowButton(open: openWindow)
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.bottom, 12)
                }
                .modifier(FileDropArea(place: .panel))
            case .settings:
                SettingsView()
                    .padding(.bottom, 10)
            case .report(let jobID):
                ReportView(jobID: jobID)
                    .padding(.bottom, 10)
            }
        }
        .transition(.opacity)
        .animation(.easeOut(duration: 0.15), value: content)
    }
}

private struct OpenWindowButton: View {
    let open: () -> Void

    var body: some View {
        Button(action: open) {
            Image(systemName: "arrow.up.left.and.arrow.down.right")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.white.opacity(0.85))
                .frame(width: AskRow.fieldHeight, height: AskRow.fieldHeight)
                .background(.white.opacity(0.1), in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help("Open in a window")
        .accessibilityLabel("Open in a window")
    }
}
