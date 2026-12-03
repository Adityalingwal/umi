import SwiftUI

// Shown under the notch by itself: the note Umi offers to keep, with No and Yes. It never takes the keyboard; a click
// answers, and it closes by itself.
struct MemoryOfferCard: View {
    let question: String
    let notchHeight: CGFloat
    let accept: () -> Void
    let refuse: () -> Void

    var body: some View {
        MemoryOfferBody(question: question, accept: accept, refuse: refuse)
        .padding(.horizontal, NotchPlace.shoulder + 14)
        .padding(.top, notchHeight + 10)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(question)
    }
}

// The same card inside the open panel, under the answer.
struct MemoryOfferRow: View {
    let question: String
    let accept: () -> Void
    let refuse: () -> Void

    var body: some View {
        MemoryOfferBody(question: question, accept: accept, refuse: refuse)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 10))
            .padding(.horizontal, 12)
            .padding(.bottom, 6)
            .accessibilityElement(children: .contain)
            .accessibilityLabel(question)
    }
}

private struct MemoryOfferBody: View {
    let question: String
    let accept: () -> Void
    let refuse: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(question)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 8) {
                Spacer(minLength: 0)
                OfferAnswerButton(title: "No", isYes: false, answer: refuse)
                OfferAnswerButton(title: "Yes", isYes: true, answer: accept)
            }
        }
    }
}

private struct OfferAnswerButton: View {
    let title: String
    let isYes: Bool
    let answer: () -> Void

    var body: some View {
        Button(action: answer) {
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.white.opacity(isYes ? 1 : 0.9))
                .frame(minWidth: 34)
                .padding(.horizontal, 10)
                .frame(height: 24)
                .background(isYes ? Color.teal : .white.opacity(0.14), in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
    }
}
