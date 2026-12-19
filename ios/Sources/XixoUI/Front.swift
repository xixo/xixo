import SwiftUI
import XixoKit

struct FrontStar: View {
    let on: Bool
    let open: () -> Void

    var body: some View {
        Button(action: open) {
            Image(systemName: on ? "star.fill" : "star")
        }
        .tint(.primary)
        .accessibilityLabel("Go to")
    }
}

struct FrontSheet: View {
    let cards: [CategoryCards.Card]
    let chosen: [Filter]
    let open: (Filter) -> Void

    @Environment(\.dismiss) private var dismiss
    @ScaledMetric(relativeTo: .headline) private var height: CGFloat = 176

    var body: some View {
        FrontRow(cards: cards, chosen: chosen) { filter in
            open(filter)
            dismiss()
        }
        .frame(maxHeight: .infinity)
        #if os(macOS)
        .frame(width: 440, height: height)
        #endif
        .presentationDetents([.height(height)])
        .presentationDragIndicator(.visible)
    }
}

private struct FrontRow: View {
    let cards: [CategoryCards.Card]
    let chosen: [Filter]
    let open: (Filter) -> Void

    @ScaledMetric(relativeTo: .headline) private var tall: CGFloat = 96

    var body: some View {
        HStack(spacing: 8) {
            ForEach(cards) { card in
                let on = chosen.contains(card.filter)
                Button { open(card.filter) } label: {
                    FrontCard(card: card, on: on).frame(height: tall)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(card.name)
                .accessibilityValue(card.count.map { $0.formatted() } ?? "")
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(.horizontal, 16)
    }
}

private struct FrontCard: View {
    let card: CategoryCards.Card
    let on: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Image(systemName: card.symbol)
                .font(.title3.weight(.medium))
            Spacer(minLength: 0)
            Text(card.name)
                .font(.subheadline.weight(.semibold))
                .minimumScaleFactor(0.7)
            Text(card.count.map(Counts.short) ?? " ")
                .font(.footnote.monospacedDigit())
                .opacity(0.6)
        }
        .lineLimit(1)
        .padding(.horizontal, 10)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .foregroundStyle(on ? AnyShapeStyle(.background) : AnyShapeStyle(.primary))
        .background(on ? AnyShapeStyle(.primary) : AnyShapeStyle(.quaternary.opacity(0.6)), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .contentShape(Rectangle())
    }
}
