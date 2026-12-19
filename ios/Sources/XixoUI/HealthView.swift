import Charts
import SwiftUI
import XixoKit

struct HealthView: View {
    let connection: Connection

    @Environment(Store.self) private var store
    @State private var health: Health?
    @State private var open: [Problem] = []
    @State private var closed: [Problem] = []
    @State private var loaded = false
    @State private var failure: String?

    private var headline: String {
        Health.headline(checks: health?.checks ?? [], problems: open.count)
    }

    private var well: Bool {
        open.isEmpty && (health?.checks ?? []).allSatisfy(\.passing)
    }

    var body: some View {
        List {
            if let failure {
                Section { Text(failure).foregroundStyle(.red) }
            } else if loaded {
                Section {
                    Label {
                        Text(headline).font(.headline)
                    } icon: {
                        mark(well)
                    }
                    ForEach(health?.checks ?? []) { check in
                        Label {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(check.title)
                                Text(check.told).font(.footnote).foregroundStyle(.secondary)
                            }
                        } icon: {
                            mark(check.passing)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }

                if !open.isEmpty {
                    Section("Open problems") { ProblemRows(problems: open) }
                }

                Section {
                    if health != nil {
                        NavigationLink("Over time") { OverTimeView(connection: connection) }
                    }
                    if !closed.isEmpty {
                        NavigationLink {
                            List { ProblemRows(problems: closed) }.navigationTitle("Closed problems")
                        } label: {
                            LabeledContent("Closed problems", value: closed.count.formatted())
                        }
                    }
                } footer: {
                    if !closed.isEmpty {
                        Text("An error closes after a day without it, and a check closes once it passes. Closed problems go after 30 days.")
                    }
                }
            }
        }
        .overlay { if !loaded { ProgressView() } }
        .navigationTitle("Health")
        .refreshable { await load() }
        .task { await load() }
    }

    private func mark(_ passing: Bool) -> some View {
        Image(systemName: passing ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
            .foregroundStyle(passing ? .green : .red)
            .accessibilityHidden(true)
    }

    private func load() async {
        do {
            let result = try await connection.health()
            health = result.health
            open = result.open ?? []
            closed = result.closed ?? []
            failure = nil
        } catch is CancellationError {
            return
        } catch {
            failure = store.failed(error)
        }
        loaded = true
    }
}

private struct OverTimeView: View {
    let connection: Connection

    @Environment(Store.self) private var store
    @State private var days = 1
    @State private var health: Health?
    @State private var failure: String?

    var body: some View {
        List {
            Section {
                Picker("Show", selection: $days) {
                    Text("1 day").tag(1)
                    Text("7 days").tag(7)
                    Text("30 days").tag(30)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
            }
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets())

            if let failure {
                Section { Text(failure).foregroundStyle(.red) }
            } else if let health, health.measures.isEmpty {
                Section { Text("xixo counts its work each hour. The first counts show within the hour.").foregroundStyle(.secondary) }
            } else {
                ForEach(health?.charts ?? []) { chart in
                    Section { ChartRow(chart: chart, days: days) }
                }
            }
        }
        .overlay { if health == nil && failure == nil { ProgressView() } }
        .navigationTitle("Over time")
        .task(id: days) { await load() }
    }

    private func load() async {
        do {
            health = try await connection.run(Operations.measures, .init(days: days)).health
            failure = nil
        } catch is CancellationError {
            return
        } catch {
            failure = store.failed(error)
        }
    }
}

private struct ChartRow: View {
    let chart: Health.Chart
    let days: Int

    @State private var selected: Date?

    private var step: TimeInterval {
        switch days {
        case 30: 86400
        case 7: 6 * 3600
        default: 3600
        }
    }

    private var shown: Health.Chart.Bar? {
        selected.flatMap { at in chart.bars.last { $0.at <= at && at.timeIntervalSince($0.at) < step } }
    }

    private var day: Date.FormatStyle {
        var style = Date.FormatStyle.dateTime.month().day()
        if days == 30 { style.timeZone = .gmt }
        return style
    }

    private func when(_ date: Date) -> String {
        date.formatted(days == 30 ? day : .dateTime.month().day().hour())
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(chart.title).font(.subheadline).foregroundStyle(.secondary)
            Text(shown?.told ?? chart.total).font(.title2.bold()).monospacedDigit()
            Text(shown.map { when($0.at) } ?? " ").font(.footnote).foregroundStyle(.secondary).accessibilityHidden(true)

            Chart(chart.bars) { bar in
                RectangleMark(xStart: .value("From", bar.at), xEnd: .value("To", bar.at.addingTimeInterval(step * 0.85)),
                              yStart: .value("None", 0), yEnd: .value(chart.title, bar.value))
                    .cornerRadius(2)
                    .accessibilityLabel(when(bar.at))
                    .accessibilityValue(bar.told)
            }
            .chartXScale(domain: Date.now.addingTimeInterval(-Double(days) * 86400 - step)...Date.now)
            .chartXSelection(value: $selected)
            .chartYScale(domain: 0...max(chart.bars.map(\.value).max() ?? 0, 1))
            .chartYAxis { AxisMarks(values: .automatic(desiredCount: 3)) }
            .chartXAxis {
                AxisMarks(values: .automatic(desiredCount: 4)) { _ in
                    AxisValueLabel(format: days == 1 ? .dateTime.hour() : day)
                }
            }
            .frame(height: 120)
        }
        .padding(.vertical, 6)
    }
}

private struct ProblemRows: View {
    let problems: [Problem]

    var body: some View {
        ForEach(problems) { problem in
            NavigationLink {
                ProblemView(problem: problem)
            } label: {
                VStack(alignment: .leading, spacing: 3) {
                    Text(problem.title).lineLimit(3)
                    Text([problem.from, problem.told()].compactMap { $0 }.joined(separator: " · "))
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
        }
    }
}

private struct ProblemView: View {
    let problem: Problem

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 4) {
                    Text(problem.title).font(.headline)
                    Text(problem.told()).font(.footnote).foregroundStyle(.secondary)
                }
            }

            if problem.cause != nil || problem.advice != nil {
                Section {
                    if let cause = problem.cause { part("Likely cause", cause) }
                    if let advice = problem.advice { part("What to try", advice) }
                } footer: {
                    if let model = problem.explainedBy {
                        Text("Written by \(model), which can be wrong.")
                    }
                }
            }

            if problem.caught {
                Section("Details") {
                    if let name = problem.errorClass { part("Error", name) }
                    if let message = problem.message, !message.isEmpty { part("Message", message) }
                    if let place = problem.place { part("Place", place) }
                    if let from = problem.from { part("Where", from) }
                    if let screen = problem.screen { part("Screen", screen) }
                    if let platform = problem.platform { part("Used", platform) }
                    if let version = problem.version { part("xixo", version) }
                    part("First seen", problem.firstAt.formatted(date: .abbreviated, time: .shortened))
                    part("Last seen", problem.lastAt.formatted(date: .abbreviated, time: .shortened))
                }
            }
        }
        .textSelection(.enabled)
        .navigationTitle("Problem")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }

    private func part(_ name: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(name).font(.footnote).foregroundStyle(.secondary)
            Text(value)
        }
    }
}
