import SwiftUI

// Shown under the notch by itself and folds away by itself; it never takes the keyboard.
struct NotchLine: View {
    let text: String
    let notchHeight: CGFloat

    var body: some View {
        Text(text)
            .font(.system(size: 12))
            .foregroundStyle(.white.opacity(0.9))
            .lineLimit(1)
            .truncationMode(.middle)
            .padding(.horizontal, NotchPlace.shoulder + 14)
            .padding(.top, notchHeight + 9)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(text)
    }
}
