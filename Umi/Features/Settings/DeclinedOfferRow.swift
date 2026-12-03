import SwiftUI

// One offer the user did not keep: Umi will not offer it again until the user deletes it here.
struct DeclinedOfferRow: View {
    let offer: DeclinedOffer
    @Environment(UmiSettings.self) private var settings

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text(offer.kind.title)
                    .font(.system(size: 11))
                    .foregroundStyle(.white.opacity(0.5))
                Text(offer.text)
                    .font(.system(size: 13))
                    .foregroundStyle(.white.opacity(0.85))
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            Button {
                settings.memory.deleteDeclined(offer.id)
            } label: {
                Image(systemName: "trash")
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.6))
                    .frame(width: 24, height: 24)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Offer this again")
            .accessibilityLabel("Delete not kept offer")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
    }
}
