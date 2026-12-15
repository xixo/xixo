import SwiftUI
import Masks
import XixoKit

struct AskView: View {
    let connection: Connection
    var about: Row?
    var thread: String?

    @Environment(Store.self) private var store
    @State private var question = ""
    @State private var noteId: String?
    @State private var turns: [Analysis] = []
    @State private var asking = false
    @State private var failure: String?
    @State private var history = AskHistory.load()
    @State private var answered = 0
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
                            if about == nil && !history.isEmpty { earlier }
                            starters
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
                    .simultaneousGesture(TapGesture().onEnded { typing = false }, including: typing ? .all : .subviews)
                }
                .defaultScrollAnchor(.bottom)
                .scrollDismissesKeyboard(.immediately)
                .onChange(of: turns.last?.said) { proxy.scrollTo(turns.last?.id, anchor: .bottom) }
            }

            HStack(alignment: .bottom, spacing: 8) {
                TextField(about == nil ? "Ask xixo anything" : "Ask about it", text: $question, axis: .vertical)
                    .lineLimit(1...6)
                    .textFieldStyle(.plain)
                    .focused($typing)
                    .submitLabel(.send)
                    .padding(.leading, 16)
                    .padding(.vertical, 12)
                    .onChange(of: question) { _, typed in
                        if typed.hasSuffix("\n") { Task { await ask() } }
                    }

                Button { Task { await ask() } } label: {
                    Image(systemName: "arrow.up")
                        .font(.body.weight(.bold))
                        .foregroundStyle(.white)
                        .frame(width: 34, height: 34)
                        .background(sendable ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.quaternary), in: Circle())
                }
                .buttonStyle(.plain)
                .disabled(!sendable)
                .accessibilityLabel("Send")
                .padding(.trailing, 6)
                .padding(.bottom, 6)
            }
            .background(.thickMaterial, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(.quaternary))
            .padding(.horizontal, 12)
            .padding(.top, 6)
            .padding(.bottom, 8)
        }
        .navigationTitle("Ask")
        .inlineTitle()
        .toolbar {
            if !turns.isEmpty {
                ToolbarItem(placement: .trailingBar) {
                    Button("New") { noteId = nil; turns = []; failure = nil; history = AskHistory.load() }
                }
            }
        }
        .onAppear { typing = turns.isEmpty && thread == nil }
        .task {
            if let thread, noteId == nil { await reopen(id: thread) }
        }
        .onChange(of: store.pending, initial: true) { _, route in
            if about == nil, route == .ask, store.take(.ask) { typing = true }
        }
        .onChange(of: store.question, initial: true) { _, text in
            guard about == nil, let text else { return }
            store.question = nil
            noteId = nil
            turns = []
            failure = nil
            question = text
            Task { await ask() }
        }
        .sensoryFeedback(.success, trigger: answered)
    }

    private var sendable: Bool {
        !question.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !asking
    }

    private struct Starter: Identifiable {
        let text: String
        let symbol: String
        let tint: Color
        var sends = true
        var id: String { text }
    }

    private var offered: [Starter] {
        if about != nil {
            return [
                Starter(text: "What is this?", symbol: "questionmark", tint: .indigo),
                Starter(text: "Sum it up in three points", symbol: "list.bullet", tint: .teal),
                Starter(text: "What else do I have like it?", symbol: "square.stack", tint: .orange)
            ]
        }
        return [
            Starter(text: "What do I still have to do?", symbol: Look.todo.symbol, tint: Look.todo.tint),
            Starter(text: "Add milk to my groceries list", symbol: "cart", tint: .orange, sends: false),
            Starter(text: "What did I save this week?", symbol: "clock", tint: .indigo),
            Starter(text: "Find my most recent receipt", symbol: "doc.text.magnifyingglass", tint: .teal)
        ]
    }

    private var starters: some View {
        VStack(alignment: .leading, spacing: 10) {
            if about == nil && history.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Ask xixo")
                        .font(.largeTitle.bold())
                    Text("It answers from your notes, files, and saved pages, keeps your todo lists, and shows where each answer came from.")
                        .foregroundStyle(.secondary)
                }
                .padding(.bottom, 8)
            }

            ForEach(offered) { starter in
                Button {
                    question = starter.text
                    if starter.sends { Task { await ask() } } else { typing = true }
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: starter.symbol)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white)
                            .frame(width: 32, height: 32)
                            .background(starter.tint.gradient, in: Circle())
                        Text(starter.text)
                            .multilineTextAlignment(.leading)
                        Spacer(minLength: 0)
                        Image(systemName: starter.sends ? "arrow.up" : "pencil")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.tertiary)
                    }
                    .padding(12)
                    .background(.quaternary.opacity(0.6), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var earlier: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Earlier questions").font(.footnote.weight(.semibold)).foregroundStyle(.secondary)
            ForEach(history) { asked in
                Button { Task { await reopen(asked) } } label: {
                    HStack(alignment: .firstTextBaseline) {
                        Text(asked.question).lineLimit(2).multilineTextAlignment(.leading)
                        Spacer()
                        Text(asked.at.formatted(.relative(presentation: .named)))
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                    }
                    .padding(12)
                    .background(.quaternary, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)
                .contextMenu {
                    Button("Delete", systemImage: "trash", role: .destructive) {
                        history.removeAll { $0.id == asked.id }
                        AskHistory.save(history)
                        Task { _ = try? await connection.run(Operations.forget, .init(id: asked.id)) }
                    }
                }
            }
        }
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
            } else if turn.unanswered {
                VStack(alignment: .leading, spacing: 4) {
                    Label(turn.ranOutOfTime ? "xixo ran out of time on this question." : "xixo could not answer this.", systemImage: "exclamationmark.triangle")
                        .font(.subheadline.weight(.medium))
                    if !turn.ranOutOfTime, let error = turn.error, !error.isEmpty {
                        Text(error)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .lineLimit(4)
                    }
                    if let asked = turn.question, turn.id == turns.last?.id {
                        Button("Ask again") {
                            question = asked
                            Task { await ask() }
                        }
                        .font(.subheadline.weight(.semibold))
                        .buttonStyle(.borderless)
                        .disabled(asking)
                        .padding(.top, 4)
                    }
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.quaternary, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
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
            if noteId == nil {
                history.insert(AskHistory.Entry(id: result.askCatalog.feed.id, question: text, at: .now), at: 0)
                history = Array(history.prefix(AskHistory.most))
                AskHistory.save(history)
            }
            noteId = result.askCatalog.feed.id
            turns.append(result.askCatalog.analysis)
            await follow(result.askCatalog.analysis.id)
        } catch {
            failure = store.failed(error)
            question = text
        }
    }

    private func reopen(_ asked: AskHistory.Entry) async {
        await reopen(id: asked.id)
    }

    private func reopen(id: String) async {
        asking = true
        failure = nil
        defer { asking = false }

        do {
            guard let feed = try await connection.run(Operations.asked, .init(id: id)).feed else {
                history.removeAll { $0.id == id }
                AskHistory.save(history)
                return
            }
            noteId = feed.id
            turns = feed.analyses.filter { $0.cause == "ask" || $0.question != nil }
                .sorted { ($0.createdAt ?? .distantPast) < ($1.createdAt ?? .distantPast) }
            if let open = turns.last, !open.isSettled, !open.isWaiting {
                asking = false
                await follow(open.id)
            }
        } catch {
            failure = store.failed(error)
        }
    }

    private func follow(_ id: String) async {
        for _ in 0..<400 {
            try? await Task.sleep(for: .seconds(1.5))
            guard !Task.isCancelled else { return }

            do {
                guard let latest = try await connection.run(Operations.analysis, .init(id: id)).analysis else { return }
                if let index = turns.firstIndex(where: { $0.id == id }) { turns[index] = latest }
                if latest.isSettled || latest.isWaiting {
                    if latest.status == "done" { answered += 1 }
                    return
                }
            } catch {
                failure = store.failed(error)
                return
            }
        }
    }
}

enum AskHistory {
    struct Entry: Codable, Identifiable, Equatable {
        let id: String
        let question: String
        let at: Date
    }

    static let most = 50
    static let key = "asked"

    static func load() -> [Entry] {
        guard let data = UserDefaults.standard.data(forKey: key) else { return [] }
        return (try? JSONDecoder().decode([Entry].self, from: data)) ?? []
    }

    static func save(_ entries: [Entry]) {
        UserDefaults.standard.set(try? JSONEncoder().encode(entries), forKey: key)
    }
}
