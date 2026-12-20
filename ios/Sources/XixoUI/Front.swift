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

enum AccountPage: String, Identifiable {
    case resources, settings, account

    var id: String { rawValue }
}

struct FrontSheet: View {
    let cards: [CategoryCards.Card]
    let chosen: [Filter]
    let person: Person?
    let open: (Filter) -> Void
    let everything: () -> Void
    let visit: (AccountPage) -> Void

    @Environment(\.dismiss) private var dismiss
    @ScaledMetric(relativeTo: .headline) private var height: CGFloat = 330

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
        }
        .buttonStyle(.plain)
        .frame(maxHeight: .infinity)
        #if os(macOS)
        .frame(width: 440, height: height)
        #endif
        .presentationDetents([.height(height)])
        .presentationDragIndicator(.visible)
    }

    private func page(_ page: AccountPage, @ViewBuilder label: () -> some View) -> some View {
        Button {
            visit(page)
            dismiss()
        } label: {
            label()
        }
    }

    private func line(_ name: String, @ViewBuilder start: () -> some View) -> some View {
        HStack(spacing: 12) {
            start().frame(width: 28)
            Text(name).font(.body.weight(.semibold)).lineLimit(1)
            Spacer(minLength: 0)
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

    private var tint: Color {
        switch card.filter {
        case .todos: .green
        case .music: .orange
        case .podcasts: .purple
        default: .cyan
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 4) {
                Image(systemName: card.symbol)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(on ? .white : tint)
                Spacer(minLength: 0)
                Text(card.count.map(Counts.short) ?? " ")
                    .font(.footnote.weight(.medium).monospacedDigit())
                    .opacity(on ? 0.85 : 0.6)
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
