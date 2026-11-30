import SwiftUI

// A row of the window's left column: the whole row is the click target, lit on hover and more when its page shows.
struct ColumnRow<Content: View>: View {
    let isSelected: Bool
    let help: String?
    let select: () -> Void
    @ViewBuilder let content: () -> Content
    @State private var isHovered = false

    var body: some View {
        Button(action: select) {
            content()
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(
                    .white.opacity(isSelected ? 0.12 : (isHovered ? 0.06 : 0)),
                    in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                )
                .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .animation(.easeOut(duration: 0.12), value: isHovered)
        .animation(.easeOut(duration: 0.12), value: isSelected)
        .help(help ?? "")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

// A part's name in the left column, such as a day or "Jobs".
struct ColumnHeader: View {
    let title: String

    var body: some View {
        Text(title)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(.white.opacity(0.45))
            .padding(.horizontal, 10)
            .padding(.top, 14)
            .padding(.bottom, 4)
            .accessibilityAddTraits(.isHeader)
    }
}

// What a part of the left column says while it has no row.
struct ColumnEmptyLine: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 12))
            .foregroundStyle(.white.opacity(0.35))
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .transition(.opacity)
    }
}
