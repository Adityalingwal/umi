import SwiftUI

// What Umi did with its memory while it answered, under the answer: "Remembered: ..." or "Memory is full".
struct MemoryLines: View {
    let lines: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            ForEach(lines, id: \.self) { line in
                HStack(alignment: .firstTextBaseline, spacing: 5) {
                    Image(systemName: "brain.head.profile")
                        .font(.system(size: 10))
                    Text(line)
                        .font(.system(size: 12))
                        .fixedSize(horizontal: false, vertical: true)
                }
                .foregroundStyle(.white.opacity(0.55))
            }
        }
        .padding(.horizontal, 6)
        .padding(.top, 2)
        .accessibilityElement(children: .combine)
    }
}
