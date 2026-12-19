import SwiftUI
import XixoKit

struct RecordingsView: View {
    let connection: Connection

    @Environment(Store.self) private var store
    @State private var page = RecordingPage.empty
    @State private var rows: [RecordingRow] = []
    @State private var loading = false
    @State private var failure: String?
    @State private var recording = false

    var body: some View {
        List {
            ForEach(days, id: \.start) { day in
                Section {
                    ForEach(day.rows) { row in
                        NavigationLink {
                            RecordingView(id: row.id, connection: connection).playerBar()
                        } label: {
                            RecordingCell(row: row)
                        }
                    }
                } header: {
                    Text(Day.named(day.start, calendar: .current))
                        .font(.headline)
                        .foregroundStyle(.primary)
                        .textCase(nil)
                }
            }

            if page.hasMore {
                HStack {
                    Spacer()
                    ProgressView()
                    Spacer()
                }
                .listRowSeparator(.hidden)
                .task { await load(more: true) }
            }
        }
        .listStyle(.plain)
        .navigationTitle("Recordings")
        .toolbar {
            #if os(iOS)
            ToolbarItem(placement: .primaryAction) {
                Button { recording = true } label: {
                    Label("Record", systemImage: "mic.badge.plus")
                }
            }
            #endif
        }
        .overlay { empty }
        .refreshable { await load() }
        .task { if rows.isEmpty { await load() } }
        #if os(iOS)
        .sheet(isPresented: $recording) {
            VoiceMemo {
                recording = false
                Task {
                    try? await Task.sleep(for: .seconds(2))
                    await load()
                }
            }
        }
        #endif
    }

    private struct DayOfRecordings {
        let start: Date
        var rows: [RecordingRow]
    }

    private var days: [DayOfRecordings] {
        var days: [DayOfRecordings] = []
        let calendar = Calendar.current

        for row in rows {
            let start = calendar.startOfDay(for: row.moment)
            if days.last?.start == start {
                days[days.count - 1].rows.append(row)
            } else {
                days.append(DayOfRecordings(start: start, rows: [row]))
            }
        }

        return days
    }

    @ViewBuilder
    private var empty: some View {
        if let failure {
            ContentUnavailableView {
                Label("Nothing loaded", systemImage: "exclamationmark.triangle")
            } description: {
                Text(failure)
            } actions: {
                Button("Try again") { Task { await load() } }
            }
        } else if loading && rows.isEmpty {
            ProgressView()
        } else if rows.isEmpty {
            ContentUnavailableView {
                Label("No recordings yet", systemImage: "waveform")
            } description: {
                Text("Record one here, share one from the Voice Memos app, or add a Mac that keeps your Voice Memos.")
            } actions: {
                #if os(iOS)
                Button("Record") { recording = true }
                    .buttonStyle(.borderedProminent)
                #endif
            }
        }
    }

    private func load(more: Bool = false) async {
        guard !loading else { return }
        loading = true
        failure = nil
        defer { loading = false }

        do {
            let after = more ? page.nextCursor : nil
            let fetched = try await connection.run(Operations.recordings, .init(after: after)).feeds
            page = fetched
            rows = more ? rows + fetched.nodes : fetched.nodes
        } catch where error.isCancellation {
        } catch {
            let said = store.failed(error)
            failure = said.flatMap(Older.said) ?? said
        }
    }
}

struct RecordingCell: View {
    let row: RecordingRow

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            ZStack {
                Circle().fill(.orange.opacity(0.18))
                Image(systemName: row.recording?.memo == true ? "mic.fill" : "waveform")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.orange)
            }
            .frame(width: 44, height: 44)

            VStack(alignment: .leading, spacing: 3) {
                Text(row.shown)
                    .font(.body.weight(.medium))
                    .lineLimit(1)

                if let summary = row.summary, !summary.isEmpty {
                    Text(summary)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }

                Text(meta)
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
            }

            Spacer(minLength: 0)

            if let duration = row.recording?.duration, duration > 0 {
                Text(Recording.length(duration))
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
    }

    private var meta: String {
        var parts = [row.moment.formatted(date: .omitted, time: .shortened)]
        if row.recording?.deleted == true { parts.append("In Recently Deleted") }
        if let parent = row.parent?.title ?? row.parent?.key { parts.append(parent) }
        return parts.joined(separator: " · ")
    }
}
