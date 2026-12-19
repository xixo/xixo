import SwiftUI
import XixoKit

struct ProblemsView: View {
    let connection: Connection

    @Environment(Store.self) private var store
    @State private var open: [Problem] = []
    @State private var closed: [Problem] = []
    @State private var loaded = false
    @State private var failure: String?

    var body: some View {
        List {
            if let failure {
                Section { Text(failure).foregroundStyle(.red) }
            }

            if !open.isEmpty {
                Section { ProblemRows(problems: open) }
            } else if loaded && failure == nil && !closed.isEmpty {
                Section { Text("No open problems").foregroundStyle(.secondary) }
            }

            if !closed.isEmpty {
                Section {
                    NavigationLink {
                        List { ProblemRows(problems: closed) }
                            .navigationTitle("Closed")
                    } label: {
                        LabeledContent("Closed", value: closed.count.formatted())
                    }
                } footer: {
                    Text("An error closes after a day without it, and a check closes once it passes. Closed problems go after 30 days.")
                }
            }
        }
        .overlay {
            if !loaded {
                ProgressView()
            } else if failure == nil && open.isEmpty && closed.isEmpty {
                ContentUnavailableView("No problems", systemImage: "checkmark.circle",
                                       description: Text("Errors xixo catches in itself, and work that stands still, show here."))
            }
        }
        .navigationTitle("Problems")
        .refreshable { await load() }
        .task { await load() }
    }

    private func load() async {
        do {
            let result = try await connection.run(Operations.problems)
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

private struct ProblemRows: View {
    let problems: [Problem]

    var body: some View {
        ForEach(problems) { problem in
            NavigationLink {
                ProblemView(problem: problem)
            } label: {
                VStack(alignment: .leading, spacing: 3) {
                    Text(problem.title).lineLimit(3)
                    Text(problem.told()).font(.footnote).foregroundStyle(.secondary)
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
