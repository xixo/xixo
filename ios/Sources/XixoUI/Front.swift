import Masks
import MasksUI
import SwiftUI
import XixoKit

struct FrontButton: View {
    let open: () -> Void

    var body: some View {
        Button(action: open) {
            Mark()
                .stroke(.white, style: StrokeStyle(lineWidth: 46 * 20 / 288, lineCap: .round, lineJoin: .round))
                .frame(width: 20, height: 20 * Mark.box.height / Mark.box.width)
                .frame(width: 32, height: 32)
                .background(Color.accentColor, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Go to")
    }
}

struct FrontSheet: View {
    let cards: [CategoryCards.Card]
    let chosen: [Filter]
    let person: Person?
    let open: (Filter) -> Void
    let everything: () -> Void
    let settings: () -> Void

    @Environment(\.dismiss) private var dismiss
    @ScaledMetric(relativeTo: .headline) private var height: CGFloat = 264

    var body: some View {
        VStack(spacing: 4) {
            FrontRow(cards: cards, chosen: chosen) { filter in
                open(filter)
                dismiss()
            }
            .padding(.bottom, 4)
            Button {
                everything()
                dismiss()
            } label: {
                line("Everything") {
                    Image(systemName: "square.grid.2x2").font(.title3)
                }
            }
            Button {
                settings()
                dismiss()
            } label: {
                line(person?.shown ?? "Account", end: "gearshape") {
                    PersonBadge(person, size: 28)
                }
            }
            .accessibilityLabel("Account and settings")
        }
        .buttonStyle(.plain)
        .frame(maxHeight: .infinity)
        #if os(macOS)
        .frame(width: 440, height: height)
        #endif
        .presentationDetents([.height(height)])
        .presentationDragIndicator(.visible)
    }

    private func line(_ name: String, end: String? = nil, @ViewBuilder start: () -> some View) -> some View {
        HStack(spacing: 12) {
            start().frame(width: 28)
            Text(name).font(.body.weight(.semibold)).lineLimit(1)
            Spacer(minLength: 0)
            if let end { Image(systemName: end).foregroundStyle(.secondary) }
        }
        .padding(.horizontal, 26)
        .frame(minHeight: 46)
        .contentShape(Rectangle())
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
