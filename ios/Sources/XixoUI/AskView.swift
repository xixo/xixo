import SwiftUI
import Masks
import XixoKit

struct AskView: View {
    let connection: Connection
    var about: Row?

    @Environment(Store.self) private var store
    @State private var question = ""
    @State private var noteId: String?
    @State private var turns: [Analysis] = []
    @State private var asking = false
    @State private var failure: String?
    @FocusState private var typing: Bool

    var body: some View {
        VStack(spacing: 0) {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 20) {
                        if let about {
                            Label("About \(about.shown)", systemImage: about.kind.symbol)
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }

                        if turns.isEmpty && !asking {
                            ContentUnavailableView("Ask your catalog", systemImage: "sparkles",
                                                   description: Text("xixo answers from what it holds and shows what it drew on."))
                                .padding(.top, 60)
                        }

                        ForEach(turns) { turn in
                            turnView(turn).id(turn.id)
                        }

                        if let failure {
                            Text(failure).foregroundStyle(.red).font(.footnote)
                        }
                    }
                    .padding()
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                    .onTapGesture { typing = false }
                }
                .scrollDismissesKeyboard(.immediately)
                .onChange(of: turns.last?.said) { proxy.scrollTo(turns.last?.id, anchor: .bottom) }
            }

            Divider()

            HStack(alignment: .bottom, spacing: 10) {
                TextField(about == nil ? "Ask anything" : "Ask about it", text: $question, axis: .vertical)
                    .lineLimit(1...5)
                    .textFieldStyle(.plain)
                    .focused($typing)
                    .submitLabel(.send)
                    .onChange(of: question) { _, typed in
                        if typed.hasSuffix("\n") { Task { await ask() } }
                    }

                Button { Task { await ask() } } label: {
                    Image(systemName: "arrow.up.circle.fill").font(.title)
                }
                .disabled(question.trimmingCharacters(in: .whitespaces).isEmpty || asking)
            }
            .padding(.horizontal)
            .padding(.vertical, 10)
            .background(.bar)
        }
        .navigationTitle("Ask")
        .inlineTitle()
        .toolbar {
            if !turns.isEmpty {
                ToolbarItem(placement: .trailingBar) {
                    Button("New") { noteId = nil; turns = []; failure = nil }
                }
            }
        }
        .navigationDestination(for: String.self) { id in
            FeedView(id: id, connection: connection)
        }
        .onAppear { typing = turns.isEmpty }
    }

    @ViewBuilder
    private func turnView(_ turn: Analysis) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            if let asked = turn.question {
                Text(asked)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(Color.accentColor.opacity(0.15), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }

            if let said = turn.said, !said.isEmpty {
                Text(markdown(said))
                    .textSelection(.enabled)
            } else if let error = turn.error, turn.status == "failed" {
                Label(error, systemImage: "exclamationmark.triangle").foregroundStyle(.red)
            } else if turn.isWaiting {
                Label(turn.waiting ?? "Waiting for a model server.", systemImage: "clock").foregroundStyle(.secondary)
            } else if turn.status == "cancelled" {
                Text("Cancelled.").foregroundStyle(.secondary)
            } else {
                HStack(spacing: 8) {
                    ProgressView()
                    Text(turn.status == "queued" ? "Queued" : "Thinking").foregroundStyle(.secondary)
                }
            }

            if !turn.drewOn.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Drew on").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    ForEach(turn.drewOn) { row in
                        NavigationLink(value: row.id) {
                            HStack(spacing: 8) {
                                Image(systemName: row.kind.symbol).foregroundStyle(.secondary)
                                Text(row.shown).lineLimit(1)
                                Spacer()
                                Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
                            }
                            .font(.subheadline)
                            .padding(10)
                            .background(.quaternary, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private func markdown(_ text: String) -> AttributedString {
        (try? AttributedString(markdown: text, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(text)
    }

    private func ask() async {
        let text = question.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !asking else { return }

        asking = true
        failure = nil
        question = ""
        typing = false
        defer { asking = false }

        do {
            let result = try await connection.run(Operations.ask, .init(question: text, feedId: noteId, aboutId: noteId == nil ? about?.id : nil))
            noteId = result.askCatalog.feed.id
            turns.append(result.askCatalog.analysis)
            await follow(result.askCatalog.analysis.id)
        } catch {
            failure = store.failed(error)
            question = text
        }
    }

    private func follow(_ id: String) async {
        for _ in 0..<400 {
            try? await Task.sleep(for: .seconds(1.5))
            guard !Task.isCancelled else { return }

            do {
                guard let latest = try await connection.run(Operations.analysis, .init(id: id)).analysis else { return }
                if let index = turns.firstIndex(where: { $0.id == id }) { turns[index] = latest }
                if latest.isSettled || latest.isWaiting { return }
            } catch {
                failure = store.failed(error)
                return
            }
        }
    }
}
