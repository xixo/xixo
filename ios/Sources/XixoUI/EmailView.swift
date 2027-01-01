import SwiftUI
import XixoKit

@MainActor
@Observable
final class Mailbox {
    private(set) var rows: [Row] = []
    private(set) var total = 0
    private(set) var loaded = false
    private(set) var failure: String?
    private(set) var moreFailed = false
    private var cursor: String?
    private var busy = false

    let sender: String?
    private let connection: Connection

    init(sender: String? = nil, connection: Connection) {
        self.sender = sender
        self.connection = connection
    }

    var hasMore: Bool { cursor != nil }

    func load() async {
        await take(after: nil)
    }

    func loadMore() async {
        guard let cursor, !busy else { return }
        await take(after: cursor)
    }

    private func take(after: String?) async {
        busy = true
        defer { busy = false }

        do {
            let operation = sender == nil ? Operations.inbox : Operations.fromSender
            let page = try await connection.run(operation, .init(sender: sender, after: after)).feeds
            let known = after == nil ? Set<String>() : Set(rows.map(\.id))
            rows = (after == nil ? [] : rows) + page.nodes.filter { !known.contains($0.id) }
            total = page.total
            cursor = page.hasMore ? page.nextCursor : nil
            failure = nil
            moreFailed = false
            loaded = true
        } catch where error.isCancellation {
        } catch {
            if after == nil { failure = error.localizedDescription } else { moreFailed = true }
            loaded = true
        }
    }
}

struct EmailView: View {
    let connection: Connection

    @AppStorage("emailBySender") private var bySender = false
    @AppStorage("catalogGrid") private var grid = false
    @State private var mailbox: Mailbox
    @State private var senders: [Sender] = []

    private static let shelved = 12

    private let actions: (Row) -> AnyView

    init(connection: Connection, actions: @escaping (Row) -> AnyView) {
        self.connection = connection
        self.actions = actions
        _mailbox = State(initialValue: Mailbox(connection: connection))
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                if !mailbox.rows.isEmpty {
                    people
                    switcher
                    if bySender, !senders.isEmpty {
                        ForEach(senders) { sender in
                            NavigationLink(value: sender) { SenderRow(sender: sender) }
                                .buttonStyle(.plain)
                            Divider().padding(.leading, 76)
                        }
                    } else {
                        MailList(mailbox: mailbox, days: true, cards: grid, actions: actions)
                    }
                }
            }
            .padding(.bottom, 24)
        }
        .overlay { MailState(mailbox: mailbox, nothing: "No email yet", hint: "Attach a mailbox in Resources to read your email here.") }
        .refreshable {
            await connection.checkMail()
            await load()
        }
        .task { if !mailbox.loaded { await load() } }
    }

    private func load() async {
        async let held: Void = mailbox.load()
        if let found = try? await connection.run(Operations.senders, Empty()).senders { senders = found }
        await held
    }

    @ViewBuilder
    private var people: some View {
        if senders.count >= 3 {
            VStack(alignment: .leading, spacing: 10) {
                Text("People").font(.title3.bold()).padding(.horizontal, 16).accessibilityAddTraits(.isHeader)
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(alignment: .top, spacing: 14) {
                        ForEach(senders.prefix(Self.shelved)) { sender in
                            NavigationLink(value: sender) {
                                VStack(spacing: 6) {
                                    Initials(sender: sender, size: 64)
                                    Text(sender.shown)
                                        .font(.caption)
                                        .lineLimit(2)
                                        .multilineTextAlignment(.center)
                                }
                                .frame(width: 76)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("\(sender.shown), \(sender.messages) messages")
                        }
                    }
                    .padding(.horizontal, 16)
                }
            }
            .padding(.top, 12)
            .padding(.bottom, 8)
        }
    }

    @ViewBuilder
    private var switcher: some View {
        if !senders.isEmpty {
            HStack(spacing: 8) {
                Choice(name: "Inbox", on: !bySender) { bySender = false }
                Choice(name: "Senders", on: bySender) { bySender = true }
                Spacer()
                Text(mailbox.total.formatted())
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .accessibilityLabel("\(mailbox.total) messages")
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)
            .padding(.bottom, 4)
        }
    }
}

struct SenderView: View {
    let sender: Sender
    let connection: Connection

    @State private var mailbox: Mailbox

    init(sender: Sender, connection: Connection) {
        self.sender = sender
        self.connection = connection
        _mailbox = State(initialValue: Mailbox(sender: sender.address, connection: connection))
    }

    private var named: Sender {
        guard sender.name == nil, let found = mailbox.rows.first?.email?.sender, found != sender.address else { return sender }
        return Sender(address: sender.address, name: found)
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                VStack(spacing: 6) {
                    Initials(sender: named, size: 96)
                        .padding(.bottom, 6)
                    Text(named.shown)
                        .font(.title2.bold())
                        .multilineTextAlignment(.center)
                    if named.name != nil {
                        Text(sender.address)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)
                    }
                    if mailbox.loaded, mailbox.failure == nil {
                        Text(mailbox.total == 1 ? "1 message" : "\(mailbox.total.formatted()) messages")
                            .font(.subheadline)
                            .foregroundStyle(.tertiary)
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 24)
                .padding(.top, 20)
                .padding(.bottom, 16)

                MailList(mailbox: mailbox, days: false)
            }
            .padding(.bottom, 24)
        }
        .overlay { if mailbox.failure != nil { MailState(mailbox: mailbox, nothing: "", hint: "") } }
        .refreshable {
            await connection.checkMail()
            await mailbox.load()
        }
        .task { if !mailbox.loaded { await mailbox.load() } }
        .navigationTitle(named.shown)
        .inlineTitle()
    }
}

private struct MailList: View {
    let mailbox: Mailbox
    let days: Bool
    var cards = false
    var actions: ((Row) -> AnyView)?

    @State private var moreShown = false

    var body: some View {
        if days {
            let grouped = Day.group(mailbox.rows, sent: true)
            ForEach(grouped) { day in
                if let title = day.title { DayHeader(title: title) }
                let whole = !cards && (!mailbox.hasMore || day.id != grouped.last?.id)
                ForEach(whole ? XixoKit.MailLine.digest(day.rows) : day.rows.map { .message($0) }) { line in
                    switch line {
                    case .message(let row): lines([row])
                    case .bundle(let sender, let rows):
                        NavigationLink(value: sender) { Bundle(sender: sender, rows: rows) }
                            .buttonStyle(.plain)
                        Divider().padding(.leading, 76)
                    }
                }
            }
        } else {
            lines(mailbox.rows)
        }
        if mailbox.hasMore { more }
    }

    private func lines(_ rows: [Row]) -> some View {
        ForEach(rows) { row in
            if cards, let email = row.email {
                NavigationLink(value: row.id) { EmailTile(row: row, email: email) }
                    .buttonStyle(.plain)
                    .contextMenu { actions?(row) }
                    .padding(.horizontal, 12)
                    .padding(.bottom, 8)
            } else if let email = row.email {
                NavigationLink(value: row.id) { MailRow(row: row, email: email, dated: !days) }
                    .buttonStyle(.plain)
                    .contextMenu { actions?(row) }
                Divider().padding(.leading, days ? 76 : 16)
            }
        }
    }

    private var more: some View {
        HStack {
            Spacer()
            if mailbox.moreFailed {
                Button("Load more") { Task { await mailbox.loadMore() } }
            } else {
                ProgressView()
            }
            Spacer()
        }
        .frame(minHeight: 44)
        .onScrollVisibilityChange(threshold: 0.1) { moreShown = $0 }
        .task(id: "\(moreShown)|\(mailbox.rows.count)") {
            guard moreShown, !mailbox.moreFailed else { return }
            await mailbox.loadMore()
        }
    }
}

private struct MailRow: View {
    let row: Row
    let email: Row.Email
    let dated: Bool

    private var sent: Date { email.sentAt ?? row.createdAt }

    private var when: String {
        if !dated { return sent.formatted(date: .omitted, time: .shortened) }
        if Calendar.current.isDateInToday(sent) { return sent.formatted(date: .omitted, time: .shortened) }
        if Calendar.current.isDate(sent, equalTo: .now, toGranularity: .year) {
            return sent.formatted(.dateTime.month(.abbreviated).day())
        }
        return sent.formatted(.dateTime.month(.abbreviated).day().year())
    }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            if !dated { Initials(email: email, size: 48) }

            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(dated ? email.subject ?? "No subject" : email.from)
                        .font(.body.weight(.semibold))
                        .lineLimit(dated ? 2 : 1)
                    Spacer(minLength: 0)
                    facts
                    Text(when)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                        .layoutPriority(1)
                }
                if !dated {
                    Text(email.subject ?? "No subject")
                        .font(.subheadline)
                        .lineLimit(1)
                }
                if let gist = row.summary ?? email.opening, !gist.isEmpty {
                    Text(gist)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var facts: some View {
        if email.messages > 1 {
            Count(number: email.messages)
                .accessibilityLabel("\(email.messages) messages in the thread")
        }
        if email.attachments > 0 {
            Image(systemName: "paperclip")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .accessibilityLabel(email.attachments == 1 ? "1 attachment" : "\(email.attachments) attachments")
        }
    }
}

private struct Count: View {
    let number: Int

    var body: some View {
        Text("\(number)")
            .font(.caption.weight(.semibold).monospacedDigit())
            .foregroundStyle(.secondary)
            .padding(.horizontal, 6)
            .frame(minWidth: 20, minHeight: 20)
            .background(.quaternary, in: Capsule())
    }
}

private struct Bundle: View {
    let sender: Sender
    let rows: [Row]

    private var subjects: [String] { rows.map { $0.email?.subject ?? "No subject" } }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Initials(sender: sender, size: 48)

            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(sender.shown)
                        .font(.body.weight(.semibold))
                        .lineLimit(1)
                    Spacer(minLength: 0)
                    Count(number: rows.count)
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.tertiary)
                }
                Text(subjects[0])
                    .font(.subheadline)
                    .lineLimit(1)
                Text(subjects.dropFirst().joined(separator: " · "))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(rows.count) messages from \(sender.shown): \(subjects.joined(separator: ", "))")
    }
}

private struct SenderRow: View {
    let sender: Sender

    var body: some View {
        HStack(spacing: 12) {
            Initials(sender: sender, size: 48)
            VStack(alignment: .leading, spacing: 2) {
                Text(sender.shown)
                    .font(.body.weight(.semibold))
                    .lineLimit(1)
                if sender.name != nil {
                    Text(sender.address)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 2) {
                Text(sender.messages.formatted())
                    .font(.subheadline.weight(.semibold).monospacedDigit())
                Text(sender.latestAt.formatted(.relative(presentation: .named, unitsStyle: .abbreviated)))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

private struct MailState: View {
    let mailbox: Mailbox
    let nothing: String
    let hint: String

    var body: some View {
        if let failure = mailbox.failure, mailbox.rows.isEmpty {
            ContentUnavailableView {
                Label("Nothing loaded", systemImage: "exclamationmark.triangle")
            } description: {
                Text(failure)
            } actions: {
                Button("Try again") { Task { await mailbox.load() } }
            }
        } else if !mailbox.loaded {
            ProgressView()
        } else if mailbox.rows.isEmpty, !nothing.isEmpty {
            ContentUnavailableView(nothing, systemImage: "envelope", description: Text(hint))
        }
    }
}
