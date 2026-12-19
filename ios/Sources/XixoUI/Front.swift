import SwiftUI
import XixoKit

struct Front: ViewModifier {
    let cards: [CategoryCards.Card]
    let chosen: [Filter]
    let shown: Bool
    let searching: Bool
    let open: (Filter) -> Void

    @State private var scrolled = false
    @ScaledMetric(relativeTo: .headline) private var tall: CGFloat = 96
    @ScaledMetric(relativeTo: .footnote) private var short: CGFloat = 40

    private let margin: CGFloat = 8
    private var small: Bool { scrolled || searching }

    func body(content: Content) -> some View {
        content
            .safeAreaInset(edge: .top, spacing: 0) {
                if shown { Color.clear.frame(height: (searching ? short : tall) + margin * 2) }
            }
            .onScrollGeometryChange(for: CGFloat.self) { scroll in
                scroll.contentOffset.y + scroll.contentInsets.top
            } action: { _, passed in
                if passed > 24 { scrolled = true } else if passed < 8 { scrolled = false }
            }
            .onChange(of: chosen) { scrolled = false }
            .overlay(alignment: .top) {
                if shown { bar }
            }
    }

    private var bar: some View {
        HStack(spacing: 8) {
            ForEach(cards) { card in
                Button { open(card.filter) } label: {
                    FrontCard(card: card, on: chosen.contains(card.filter), small: small)
                        .frame(height: small ? short : tall)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, margin)
        .background {
            Rectangle().fill(.bar).ignoresSafeArea(edges: .top).opacity(small ? 1 : 0)
        }
        .animation(.snappy(duration: 0.25), value: small)
    }
}

struct FrontCard: View {
    let card: CategoryCards.Card
    let on: Bool
    let small: Bool

    var body: some View {
        let layout = small ? AnyLayout(HStackLayout(spacing: 5)) : AnyLayout(VStackLayout(alignment: .leading, spacing: 1))

        layout {
            Image(systemName: card.symbol)
                .font(small ? .footnote.weight(.semibold) : .title3.weight(.medium))
            if !small { Spacer(minLength: 0) }
            Text(card.name)
                .font(small ? .footnote.weight(.semibold) : .subheadline.weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            if !small {
                Text(card.count.map(Counts.short) ?? " ")
                    .font(.footnote.monospacedDigit())
                    .opacity(0.6)
                    .lineLimit(1)
            }
        }
        .padding(.horizontal, small ? 6 : 10)
        .padding(.vertical, small ? 0 : 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: small ? .center : .leading)
        .foregroundStyle(on ? AnyShapeStyle(.background) : AnyShapeStyle(.primary))
        .background(on ? AnyShapeStyle(.primary) : AnyShapeStyle(.quaternary.opacity(0.6)), in: RoundedRectangle(cornerRadius: small ? 20 : 18, style: .continuous))
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(card.name)
        .accessibilityValue(card.count.map { $0.formatted() } ?? "")
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
    }
}
