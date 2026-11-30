import SwiftUI

struct ReportText: View {
    let text: AttributedString
    var isStrong = false

    var body: some View {
        Text(text)
            .font(.system(size: 13, weight: isStrong ? .semibold : .regular))
            .foregroundStyle(.white.opacity(isStrong ? 1 : 0.85))
            .tint(Color(red: 0.45, green: 0.72, blue: 1))
            .fixedSize(horizontal: false, vertical: true)
    }
}
