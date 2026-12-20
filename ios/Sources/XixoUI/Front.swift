import Masks
import MasksUI
import SwiftUI
import XixoKit

struct FrontButton: View {
    let filtersOn: Int
    let open: () -> Void

    var body: some View {
        Button(action: open) {
            Mark()
                .stroke(.white, style: StrokeStyle(lineWidth: 46 * 20 / 288, lineCap: .round, lineJoin: .round))
                .frame(width: 20, height: 20 * Mark.box.height / Mark.box.width)
                .frame(width: 32, height: 32)
                .background(Color.accentColor, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                .overlay(alignment: .topTrailing) {
                    if filtersOn > 0 {
                        Text("\(filtersOn)")
                            .font(.caption2.weight(.bold).monospacedDigit())
                            .foregroundStyle(.white)
                            .frame(minWidth: 17, minHeight: 17)
                            .background(.orange, in: Circle())
                            .offset(x: 6, y: -6)
                    }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(filtersOn == 0 ? "Go to" : filtersOn == 1 ? "Go to, 1 filter on" : "Go to, \(filtersOn) filters on")
    }
}

enum AccountPage: String, Identifiable {
    case resources, settings, account

    var id: String { rawValue }
}

struct FrontSheet: View {
    let cards: [CategoryCards.Card]
    let chosen: [Filter]
    let filtersOn: Int
    let form: FilterForm
    let person: Person?
    let open: (Filter) -> Void
    let everything: () -> Void
    let visit: (AccountPage) -> Void

    @Environment(\.dismiss) private var dismiss
    @ScaledMetric(relativeTo: .headline) private var height: CGFloat = 376
    @State private var filtering = false
    @State private var detent: PresentationDetent?

    private var short: PresentationDetent { .height(height) }

    var body: some View {
        NavigationStack {
            menu
                #if os(iOS)
                .toolbar(.hidden, for: .navigationBar)
                #endif
                .navigationDestination(isPresented: $filtering) {
                    form.toolbar {
                        ToolbarItem(placement: .primaryAction) { form.reset }
                    }
                    .tint(.primary)
                }
        }
        #if os(macOS)
        .frame(width: 440, height: filtering ? 620 : height)
        #endif
        .presentationDetents([short, .large], selection: Binding(get: { detent ?? short }, set: { detent = $0 }))
        .presentationDragIndicator(.visible)
        .onChange(of: filtering) { _, on in
            withAnimation { detent = on ? .large : short }
        }
    }

    private var menu: some View {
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
            Button { filtering = true } label: {
                line("Filters", count: filtersOn, opens: true) {
                    Image(systemName: "line.3.horizontal.decrease").font(.title3)
                }
            }
            .accessibilityLabel(filtersOn > 0 ? "Filters, \(filtersOn) on" : "Filters")
            page(.resources) {
                line("Resources") {
                    Image(systemName: "externaldrive.connected.to.line.below").font(.title3)
                }
            }
            page(.settings) {
                line("Settings") {
                    Image(systemName: "gearshape").font(.title3)
                }
            }
            page(.account) {
                line(person?.shown ?? "Account") {
                    PersonBadge(person, size: 28)
                }
            }
            .accessibilityLabel("Account")
            Spacer(minLength: 0)
        }
        .padding(.top, 26)
        .buttonStyle(.plain)
    }

    private func page(_ page: AccountPage, @ViewBuilder label: () -> some View) -> some View {
        Button {
            visit(page)
            dismiss()
        } label: {
            label()
        }
    }

    private func line(_ name: String, count: Int = 0, opens: Bool = false, @ViewBuilder start: () -> some View) -> some View {
        HStack(spacing: 12) {
            start().frame(width: 28)
            Text(name).font(.body.weight(.semibold)).lineLimit(1)
            Spacer(minLength: 0)
            if count > 0 {
                Text("\(count) on").font(.subheadline).foregroundStyle(.secondary)
            }
            if opens {
                Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
            }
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

    @ScaledMetric(relativeTo: .headline) private var tall: CGFloat = 62

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(cards) { card in
                    let on = chosen.contains(card.filter)
                    Button { open(card.filter) } label: {
                        FrontCard(card: card, on: on)
                            .frame(height: tall)
                            .containerRelativeFrame(.horizontal) { width, _ in
                                let shown = cards.count > 4 ? 4.4 : CGFloat(max(1, cards.count))
                                return (width - 8 * (shown - 1).rounded(.down)) / shown
                            }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(card.name)
                    .accessibilityValue(card.count.map { $0.formatted() } ?? "")
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
        }
        .contentMargins(.horizontal, 16, for: .scrollContent)
        .scrollIndicators(.hidden)
        .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
        .fixedSize(horizontal: false, vertical: true)
    }
}

private struct FrontCard: View {
    let card: CategoryCards.Card
    let on: Bool

    private var tint: Color {
        switch card.filter {
        case .todos: .green
        case .music: .orange
        case .podcasts: .purple
        case .family(let keys, _) where keys == ["email"]: .pink
        default: .cyan
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 2) {
                Image(systemName: card.symbol)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(on ? .white : tint)
                Spacer(minLength: 0)
                Text(card.count.map(Counts.short) ?? " ")
                    .font(.footnote.weight(.medium).monospacedDigit())
                    .opacity(on ? 0.85 : 0.6)
                    .minimumScaleFactor(0.7)
                    .layoutPriority(1)
            }
            Text(card.name)
                .font(.subheadline.weight(.semibold))
                .minimumScaleFactor(0.7)
        }
        .lineLimit(1)
        .padding(.horizontal, 10)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .foregroundStyle(on ? .white : .primary)
        .background(on ? tint : tint.opacity(0.14), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .contentShape(Rectangle())
    }
}

extension View {
    func closable(_ close: @escaping () -> Void) -> some View {
        NavigationStack {
            toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done", action: close)
                }
            }
        }
    }
}
