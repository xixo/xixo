import SwiftUI
import XixoKit

struct Filters: Equatable {
    static let spans: [(key: String, name: String)] = [
        ("day", "Today"), ("week", "This week"), ("month", "This month"), ("year", "This year"),
    ]
    static let states: [(key: String, name: String)] = [
        ("analyzed", "Analyzed"), ("waiting", "Waiting"), ("parked", "Parked"), ("failed", "Failed"),
    ]

    var oldest = false
    var within: String?
    var analysis: String?
    var folder: Place?

    var narrowing: Bool { within != nil || analysis != nil || folder != nil }

    var key: String {
        "\(oldest)|\(within ?? "")|\(analysis ?? "")|\(folder?.id ?? "")"
    }
}

struct FilterBar: View {
    @Binding var filters: Filters
    let folders: [Place]
    let sorting: Bool

    @Environment(\.colorScheme) private var scheme

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                if sorting {
                    Menu {
                        Picker("Sort", selection: $filters.oldest) {
                            Text("Newest first").tag(false)
                            Text("Oldest first").tag(true)
                        }
                    } label: {
                        pill(filters.oldest ? "Oldest first" : "Newest first", symbol: "arrow.up.arrow.down", on: filters.oldest)
                    }
                }

                Menu {
                    Picker("Added", selection: $filters.within) {
                        Text("Any time").tag(String?.none)
                        ForEach(Filters.spans, id: \.key) { span in Text(span.name).tag(Optional(span.key)) }
                    }
                } label: {
                    pill(Filters.spans.first { $0.key == filters.within }?.name ?? "Added", on: filters.within != nil)
                }

                if !folders.isEmpty {
                    Menu {
                        Picker("Folder", selection: $filters.folder) {
                            Text("Every folder").tag(Place?.none)
                            ForEach(folders) { folder in Text(folder.shown).tag(Optional(folder)) }
                        }
                    } label: {
                        pill(filters.folder?.shown ?? "Folder", on: filters.folder != nil)
                    }
                }

                Menu {
                    Picker("Analysis", selection: $filters.analysis) {
                        Text("Any analysis").tag(String?.none)
                        ForEach(Filters.states, id: \.key) { state in Text(state.name).tag(Optional(state.key)) }
                    }
                } label: {
                    pill(Filters.states.first { $0.key == filters.analysis }?.name ?? "Analysis", on: filters.analysis != nil)
                }

                if filters.narrowing || filters.oldest {
                    Button { filters = Filters() } label: {
                        Image(systemName: "xmark")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .frame(width: 28, height: 28)
                    }
                    .accessibilityLabel("Clear filters")
                }
            }
            .padding(.horizontal, 16)
        }
        .scrollClipDisabled()
        .menuOrder(.fixed)
        .menuStyle(.button)
        .buttonStyle(.plain)
        .tint(.primary)
    }

    private func pill(_ title: String, symbol: String? = nil, on: Bool) -> some View {
        HStack(spacing: 4) {
            if let symbol { Image(systemName: symbol).font(.caption2.weight(.semibold)) }
            Text(title).lineLimit(1)
            Image(systemName: "chevron.down").font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
        }
        .font(.footnote.weight(.medium))
        .foregroundStyle(.primary)
        .environment(\.colorScheme, on ? (scheme == .dark ? .light : .dark) : scheme)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(on ? AnyShapeStyle(.primary) : AnyShapeStyle(.quaternary.opacity(0.6)), in: Capsule())
    }
}

struct ActiveSearch: View {
    let summary: String
    let edit: () -> Void
    let clear: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Button(action: edit) {
                HStack(spacing: 8) {
                    Image(systemName: "line.3.horizontal.decrease")
                        .font(.footnote.weight(.semibold))
                    Text(summary)
                        .font(.subheadline.weight(.medium))
                        .lineLimit(1)
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Showing \(summary)")
            .accessibilityHint("Opens search to change it.")

            Button(action: clear) {
                Image(systemName: "xmark.circle.fill")
                    .font(.body)
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Clear search")
        }
        .foregroundStyle(.primary)
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(.quaternary.opacity(0.6), in: Capsule())
        .padding(.horizontal, 16)
    }
}
