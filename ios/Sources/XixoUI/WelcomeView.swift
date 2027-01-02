import SwiftUI
import XixoKit

struct WelcomeView: View {
    let connection: Connection
    let changed: () async -> Void

    @Environment(Store.self) private var store
    @Environment(\.openURL) private var openURL
    @State private var attaching = false
    @State private var linkingUp = false

    private static let docs = URL(string: "https://docs.xixo.network/")!
    private static let agents = URL(string: "https://docs.xixo.network/guides/connect-an-agent/")!

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("Welcome")
                    .font(.largeTitle.bold())
                    .padding(.bottom, 12)

                Button { store.pending = .photos } label: {
                    Label("Choose photos", systemImage: "photo.on.rectangle")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)

                HStack(spacing: 12) {
                    Button { store.pending = .note } label: {
                        Label("Add a note", systemImage: "note.text").frame(maxWidth: .infinity)
                    }
                    Button { store.pending = .link } label: {
                        Label("Keep a link", systemImage: "link").frame(maxWidth: .infinity)
                    }
                }
                .buttonStyle(.bordered)

                VStack(spacing: 0) {
                    Divider()
                    row("Link up a machine", symbol: "desktopcomputer") { linkingUp = true }
                    row("Connect an agent", symbol: "powerplug", leaves: true) { openURL(Self.agents) }
                    row("Add a resource", symbol: "externaldrive.badge.plus") { attaching = true }
                    row("Read the docs", symbol: "book", leaves: true) { openURL(Self.docs) }
                }
                .padding(.top, 20)
            }
            .controlSize(.large)
            .padding(.horizontal, 20)
            .padding(.top, 24)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
        }
        .sheet(isPresented: $attaching, onDismiss: { Task { await changed() } }) {
            AddResource(connection: connection)
        }
        .sheet(isPresented: $linkingUp, onDismiss: { Task { await changed() } }) {
            LinkUpSheet(connection: connection)
        }
    }

    private func row(_ title: String, symbol: String, leaves: Bool = false, action: @escaping () -> Void) -> some View {
        VStack(spacing: 0) {
            Button(action: action) {
                HStack(spacing: 14) {
                    Image(systemName: symbol)
                        .frame(width: 24)
                        .foregroundStyle(.secondary)
                    Text(title)
                    Spacer()
                    Image(systemName: leaves ? "arrow.up.right" : "chevron.right")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.tertiary)
                }
                .frame(minHeight: 52)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            Divider()
        }
    }
}

struct LinkUpSheet: View {
    let connection: Connection

    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var found: Operations.ResourcesResult?
    @State private var failure: String?

    var body: some View {
        NavigationStack {
            Group {
                if let linkUp = found?.linkUp {
                    LinkUpView(connection: connection, linkUp: linkUp) { await load() }
                } else if found != nil {
                    List {
                        AdministratorSection(about: "Administrators can link up machines.") { await load() }
                    }
                    .navigationTitle("Link up a machine")
                    .inlineTitle()
                } else if let failure {
                    ContentUnavailableView("Resources did not load", systemImage: "exclamationmark.triangle", description: Text(failure))
                } else {
                    ProgressView()
                }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } }
            }
        }
        .task { await load() }
    }

    private func load() async {
        do {
            found = try await connection.run(Operations.resources, .init())
        } catch is CancellationError {
        } catch {
            failure = store.failed(error)
        }
    }
}
