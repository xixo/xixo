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
    @ScaledMetric(relativeTo: .headline) private var height: CGFloat = 326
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
            #if os(iOS)
            Spacer(minLength: 0)
            account
            settings
            resources
            filters
            places.padding(.top, 4)
            #else
            places.padding(.bottom, 4)
            filters
            resources
            settings
            account
            Spacer(minLength: 0)
            #endif
        }
        .padding(.top, 26)
        .buttonStyle(.plain)
    }

    private var places: some View {
        FrontRow(cards: cards, chosen: chosen) { filter in
            open(filter)
            dismiss()
        } everything: {
            everything()
            dismiss()
        }
    }

    private var filters: some View {
        Button { filtering = true } label: {
            line("Filters", count: filtersOn, opens: true) {
                Image(systemName: "line.3.horizontal.decrease").font(.title3)
            }
        }
        .accessibilityLabel(filtersOn > 0 ? "Filters, \(filtersOn) on" : "Filters")
    }

    private var resources: some View {
        page(.resources) {
            line("Resources") {
                Image(systemName: "externaldrive.connected.to.line.below").font(.title3)
            }
        }
    }

    private var settings: some View {
        page(.settings) {
            line("Settings") {
                Image(systemName: "gearshape").font(.title3)
            }
        }
    }

    private var account: some View {
        page(.account) {
            line(person?.shown ?? "Account") {
                PersonBadge(person, size: 28)
            }
        }
        .accessibilityLabel("Account")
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
    let everything: () -> Void

    @ScaledMetric(relativeTo: .headline) private var tall: CGFloat = 62

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                tile("Everything", tint: .accentColor, on: chosen.isEmpty, press: everything)
                ForEach(cards) { card in
                    tile(card.name, symbol: card.symbol, count: card.count, tint: card.tint, on: chosen.contains(card.filter)) {
                        open(card.filter)
                    }
                }
            }
        }
        .contentMargins(.horizontal, 16, for: .scrollContent)
        .scrollIndicators(.hidden)
        .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
        .fixedSize(horizontal: false, vertical: true)
    }

    private func tile(_ name: String, symbol: String? = nil, count: Int? = nil, tint: Color, on: Bool, press: @escaping () -> Void) -> some View {
        Button(action: press) {
            FrontCard(name: name, symbol: symbol, count: count, tint: tint, on: on)
                .frame(height: tall)
                .containerRelativeFrame(.horizontal) { width, _ in
                    let shown = cards.count > 3 ? 4.4 : CGFloat(cards.count + 1)
                    return (width - 8 * (shown - 1).rounded(.down)) / shown
                }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(name)
        .accessibilityValue(count.map { $0.formatted() } ?? "")
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

private extension CategoryCards.Card {
    var tint: Color {
        switch filter {
        case .todos: .green
        case .music: .orange
        case .videos: .indigo
        case .podcasts: .purple
        case .browser: .blue
        case .family(let keys, _) where keys == ["email"]: .pink
        default: .cyan
        }
    }
}

private struct FrontCard: View {
    let name: String
    let symbol: String?
    let count: Int?
    let tint: Color
    let on: Bool

    @ScaledMetric(relativeTo: .body) private var wide: CGFloat = 22

    @ViewBuilder private var icon: some View {
        if let symbol {
            Image(systemName: symbol).font(.body.weight(.semibold))
        } else {
            Mark()
                .stroke(style: StrokeStyle(lineWidth: 46 * wide / 288, lineCap: .round, lineJoin: .round))
                .frame(width: wide, height: wide * Mark.box.height / Mark.box.width)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 2) {
                icon.foregroundStyle(on ? .white : tint)
                Spacer(minLength: 0)
                Text(count.map(Counts.short) ?? " ")
                    .font(.footnote.weight(.medium).monospacedDigit())
                    .opacity(on ? 0.85 : 0.6)
                    .minimumScaleFactor(0.7)
                    .layoutPriority(1)
            }
            Text(name)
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
