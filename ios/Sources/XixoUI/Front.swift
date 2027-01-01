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
    @Environment(Store.self) private var store
    @State private var height: CGFloat = 420

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 8), count: 2)

    private var kinds: [CategoryCards.Card] {
        form.cards.filter { card in card.listed && !cards.contains { $0.id == card.id } }
    }

    private var more: [CategoryCards.Card] {
        form.cards.filter { !$0.main }
    }

    var body: some View {
        VStack(spacing: 14) {
            places
            Divider()
            form
            Divider()
            VStack(spacing: 2) {
                switcher
                foot
            }
        }
        .task { await store.refresh() }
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
        LazyVGrid(columns: columns, spacing: 2) {
            place("Everything", on: chosen.isEmpty) {
                everything()
                dismiss()
            }
            ForEach(cards) { card in
                place(card.name, symbol: card.symbol, on: chosen.contains(card.filter)) {
                    open(card.filter)
                    dismiss()
                }
            }
            ForEach(kinds) { card in
                place(card.name, symbol: card.symbol, on: chosen.contains(card.filter)) {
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
                    Label(card.name, systemImage: card.symbol)
                }
            }
        } label: {
            FrontPlace(name: on?.name ?? "More", symbol: on?.symbol ?? "ellipsis", on: on != nil)
        }
        .accessibilityLabel("More kinds")
    }

    private func place(_ name: String, symbol: String? = nil, on: Bool, press: @escaping () -> Void) -> some View {
        Button(action: press) {
            FrontPlace(name: name, symbol: symbol, on: on)
        }
        .accessibilityLabel(name)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

private var here: String {
        guard let site = store.site else { return "xixo" }
        return site.place?.name ?? Address.display(site.origin)
    }
    
    private var switcher: some View {
        Menu {
            ForEach(store.site?.others ?? []) { place in
                Button(place.name) {
                    dismiss()
                    Task { await store.open(place) }
                }
            }
            ForEach(store.logins) { login in
                Button {
                    dismiss()
                    Task { await store.open(login) }
                } label: {
                    Text(login.name)
                    if let person = login.person { Text(person) }
                }
            }
            Divider()
            Button {
                dismiss()
                store.add()
            } label: {
                Label("Add a xixo…", systemImage: "plus")
            }
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "arrow.left.arrow.right")
                    .font(.body)
                    .frame(width: 28)
                Text(here).font(.body.weight(.semibold)).lineLimit(1)
                Spacer(minLength: 8)
                Image(systemName: "chevron.up.chevron.down").font(.footnote).foregroundStyle(.secondary)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .padding(.horizontal, 6)
        .accessibilityLabel("Switch xixo, now \(here)")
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

private struct FrontPlace: View {
    let name: String
    let symbol: String?
    let on: Bool

    @ScaledMetric(relativeTo: .body) private var wide: CGFloat = 20

    @ViewBuilder private var icon: some View {
        if let symbol {
            Image(systemName: symbol)
        } else {
            Mark()
                .stroke(style: StrokeStyle(lineWidth: 46 * wide / 288, lineCap: .round, lineJoin: .round))
                .frame(width: wide, height: wide * Mark.box.height / Mark.box.width)
        }
    }

    var body: some View {
        HStack(spacing: 10) {
            icon
                .frame(width: 26)
                .foregroundStyle(on ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.secondary))
            Text(name)
                .font(.body.weight(on ? .semibold : .regular))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .background(Color.accentColor.opacity(on ? 0.14 : 0), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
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
