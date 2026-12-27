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
    @ScaledMetric(relativeTo: .headline) private var tall: CGFloat = 62
    @State private var height: CGFloat = 420

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 8), count: 4)

    private var kinds: [CategoryCards.Card] {
        form.cards.filter { card in card.listed && !cards.contains { $0.id == card.id } }
    }

    private var more: [CategoryCards.Card] {
        form.cards.filter { !$0.main }
    }

    var body: some View {
        VStack(spacing: 14) {
            places
            form
            Divider()
            foot
        }
        .padding(.horizontal, 16)
        .padding(.top, 28)
        .padding(.bottom, 10)
        .buttonStyle(.plain)
        .fixedSize(horizontal: false, vertical: true)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
        #if os(macOS)
        .frame(width: 440)
        #endif
        .presentationDetents([.height(height)])
        .presentationDragIndicator(.visible)
    }

    private var places: some View {
        LazyVGrid(columns: columns, spacing: 8) {
            tile("Everything", tint: .accentColor, on: chosen.isEmpty) {
                everything()
                dismiss()
            }
            ForEach(cards) { card in
                tile(card.name, symbol: card.symbol, count: card.count, tint: card.tint, on: chosen.contains(card.filter)) {
                    open(card.filter)
                    dismiss()
                }
            }
            ForEach(kinds) { card in
                tile(card.name, symbol: card.symbol, count: card.count, tint: card.tint, on: chosen.contains(card.filter)) {
                    form.pick(card.filter)
                    dismiss()
                }
            }
            if !more.isEmpty { others }
        }
    }

    private var others: some View {
        let on = more.first { chosen.contains($0.filter) }

        return Menu {
            ForEach(more) { card in
                Button {
                    form.pick(card.filter)
                    dismiss()
                } label: {
                    Label("\(card.name), \(Counts.short(card.count ?? 0))", systemImage: card.symbol)
                }
            }
        } label: {
            FrontCard(name: on?.name ?? "More", symbol: on?.symbol ?? "ellipsis", count: on?.count ?? more.count, tint: .gray, on: on != nil)
                .frame(height: tall)
        }
        .accessibilityLabel("More kinds")
    }

    private func tile(_ name: String, symbol: String? = nil, count: Int? = nil, tint: Color, on: Bool, press: @escaping () -> Void) -> some View {
        Button(action: press) {
            FrontCard(name: name, symbol: symbol, count: count, tint: tint, on: on)
                .frame(height: tall)
        }
        .accessibilityLabel(name)
        .accessibilityValue(count.map { $0.formatted() } ?? "")
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private var foot: some View {
        HStack(spacing: 4) {
            page(.account) {
                HStack(spacing: 10) {
                    PersonBadge(person, size: 28)
                    Text(person?.shown ?? "Account").font(.body.weight(.semibold)).lineLimit(1)
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .accessibilityLabel("Account")

            Spacer(minLength: 8)

            page(.resources) { key("externaldrive.connected.to.line.below") }
                .accessibilityLabel("Resources")
            page(.settings) { key("gearshape") }
                .accessibilityLabel("Settings")
        }
        .padding(.horizontal, 6)
    }

    private func key(_ symbol: String) -> some View {
        Image(systemName: symbol)
            .font(.title3)
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
    }

    private func page(_ page: AccountPage, @ViewBuilder label: () -> some View) -> some View {
        Button {
            visit(page)
            dismiss()
        } label: {
            label()
        }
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
