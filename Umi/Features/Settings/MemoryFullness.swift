import SwiftUI

// How much of the memory's room the notes use, as a bar and as numbers.
struct MemoryFullness: View {
    let used: Int
    let limit: Int

    private var fraction: Double {
        min(1, Double(used) / Double(limit))
    }

    private var numbers: String {
        let style = IntegerFormatStyle<Int>.number.locale(Locale(identifier: "en_US"))
        return "\(used.formatted(style)) of \(limit.formatted(style))"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Room used")
                    .font(.system(size: 13))
                    .foregroundStyle(.white)
                Spacer(minLength: 0)
                Text(numbers)
                    .font(.system(size: 12))
                    .monospacedDigit()
                    .foregroundStyle(.white.opacity(0.6))
            }
            Capsule()
                .fill(.white.opacity(0.1))
                .frame(height: 6)
                .overlay(alignment: .leading) {
                    GeometryReader { bar in
                        Capsule()
                            .fill(fraction > 0.9 ? Color.orange : Color.teal)
                            .frame(width: bar.size.width * fraction)
                    }
                }
        }
        .padding(.horizontal, 12)
        .animation(.easeOut(duration: 0.2), value: fraction)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Room used")
        .accessibilityValue(numbers + " characters")
    }
}
