#if os(iOS)
import SwiftUI
import XixoKit

struct HackerNewsView: View {
    var query = ""

    @State private var list = HackerNews.Marks.shared.list
    @State private var ids: [HackerNews.List: [Int]] = [:]
    @State private var stories: [HackerNews.List: [HackerNews.Item]] = [:]
    @State private var failure: String?
    @State private var more = false
    @State private var position = ScrollPosition(idType: Int.self)

    private let reader = HackerNews.Reader()
    private let marks = HackerNews.Marks.shared

    private var said: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var held: [HackerNews.Item]? { stories[list] }
    private var shown: [HackerNews.Item] {
        (held ?? []).filter { said.isEmpty || ($0.title ?? "").localizedStandardContains(said) || ($0.site ?? "").localizedStandardContains(said) }
    }

    var body: some View {
        List {
            Section {
                ForEach(shown) { story in
                    NavigationLink(value: Story(item: story)) {
                        StoryRow(story: story, opened: marks.opened(story.id), kept: marks.kept(story.id))
                    }
                    .id(story.id)
                    .onAppear { reached(story) }
                }
                if more, said.isEmpty {
                    ProgressView().frame(maxWidth: .infinity)
                }
            } header: {
                ScrollView(.horizontal) {
                    HStack(spacing: 8) {
                        ForEach(HackerNews.List.allCases) { choice in
                            Choice(name: choice.name, on: list == choice) { list = choice }
                        }
                    }
                    .padding(.horizontal, 16)
                }
                .scrollIndicators(.hidden)
                .listRowInsets(EdgeInsets())
                .textCase(nil)
                .padding(.vertical, 8)
            }
        }
        .listStyle(.plain)
        .scrollPosition($position)
        .overlay { empty }
        .navigationDestination(for: Story.self) { story in
            StoryView(story: story.item)
        }
        .task(id: list) {
            marks.list = list
            if stories[list] == nil { await load() }
            if let stopped = marks.stopped(in: list) { position.scrollTo(id: stopped, anchor: .top) }
        }
        .onScrollTargetVisibilityChange(idType: Int.self, threshold: 0.5) { visible in
            if let first = visible.first { marks.stop(at: first, in: list) }
        }
        .refreshable {
            marks.stop(at: nil, in: list)
            await load()
        }
    }

    private func load() async {
        failure = nil
        do {
            let found = try await reader.ids(list)
            ids[list] = found
            stories[list] = await reader.items(Array(found.prefix(HackerNews.page)))
        } catch where error.isCancellation {
        } catch {
            failure = error.localizedDescription
        }
    }

    private func reached(_ story: HackerNews.Item) {
        guard !more, said.isEmpty, story.id == held?.last?.id, let all = ids[list], let loaded = held,
              loaded.count < all.count else { return }

        let wanted = list
        more = true
        Task {
            let next = await reader.items(Array(all.dropFirst(loaded.count).prefix(HackerNews.page)))
            let have = Set((stories[wanted] ?? []).map(\.id))
            stories[wanted, default: []] += next.filter { !have.contains($0.id) }
            more = false
        }
    }

    @ViewBuilder
    private var empty: some View {
        if held == nil, let failure {
            ContentUnavailableView {
                Label("Hacker News did not load", systemImage: "exclamationmark.triangle")
            } description: {
                Text(failure)
            } actions: {
                Button("Try again") { Task { await load() } }
            }
        } else if held == nil {
            ProgressView()
        } else if shown.isEmpty, !said.isEmpty {
            ContentUnavailableView.search(text: said)
        }
    }
}

struct Story: Hashable {
    let item: HackerNews.Item
}

private struct StoryRow: View {
    let story: HackerNews.Item
    let opened: Bool
    let kept: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(story.title ?? "Untitled")
                    .font(.body.weight(opened ? .regular : .semibold))
                    .foregroundStyle(opened ? .secondary : .primary)
                if kept {
                    Image(systemName: "tray.and.arrow.down.fill")
                        .font(.caption)
                        .foregroundStyle(.tint)
                        .accessibilityLabel("Kept")
                }
            }
            Text(StoryLine.said(story))
                .font(.footnote)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
        .accessibilityValue(opened ? "Opened" : "")
    }
}

enum StoryLine {
    static func said(_ story: HackerNews.Item) -> String {
        var parts: [String] = []
        if let site = story.site { parts.append(site) }
        if let score = story.score { parts.append(score == 1 ? "1 point" : "\(score) points") }
        parts.append(story.comments == 1 ? "1 comment" : "\(story.comments) comments")
        if let posted = story.posted { parts.append(posted.formatted(.relative(presentation: .named))) }
        return parts.joined(separator: " · ")
    }
}

struct StoryView: View {
    let story: HackerNews.Item

    @State private var thread: [HackerNews.Comment]?
    @State private var folded: Set<Int> = []
    @State private var failure: String?

    private let reader = HackerNews.Reader()

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 8) {
                    Text(story.title ?? "Untitled").font(.title3.weight(.semibold))
                    Text(StoryLine.said(story)).font(.footnote).foregroundStyle(.secondary)
                    if let by = story.by {
                        Text("Posted by \(by)").font(.footnote).foregroundStyle(.secondary)
                    }
                    if let text = story.text {
                        Text(Self.attributed(text)).font(.callout).padding(.top, 4)
                    }
                }
                .padding(.vertical, 4)
                if story.url != nil {
                    Button {
                        Browser.shared.open(story.link, story: story.id)
                    } label: {
                        Label("Read \(story.site ?? "the page")", systemImage: "safari")
                    }
                }
            }

            Section(story.comments == 1 ? "1 comment" : "\(story.comments) comments") {
                if let thread {
                    ForEach(rows(thread), id: \.comment.id) { row in
                        CommentRow(comment: row.comment, depth: row.depth, folded: folded.contains(row.comment.id)) {
                            if folded.contains(row.comment.id) { folded.remove(row.comment.id) } else { folded.insert(row.comment.id) }
                        }
                    }
                    if thread.isEmpty {
                        Text("No comments yet").foregroundStyle(.secondary)
                    }
                } else if let failure {
                    Text(failure).foregroundStyle(.secondary)
                } else {
                    ProgressView().frame(maxWidth: .infinity)
                }
            }
        }
        .navigationTitle(story.site ?? "Hacker News")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Open on Hacker News", systemImage: "bubble.left.and.bubble.right") {
                    Browser.shared.open(story.discussion)
                }
            }
        }
        .opensLinksInside()
        .task {
            HackerNews.Marks.shared.open(story.id)
            guard thread == nil else { return }
            let found = await reader.thread(story) { partial in
                await MainActor.run { thread = partial }
            }
            if found.isEmpty, story.comments > 0 {
                failure = "The comments did not load. Pull down to try again."
            } else {
                thread = found
            }
        }
        .refreshable {
            failure = nil
            thread = await reader.thread(story)
        }
    }

    private struct Row {
        let comment: HackerNews.Comment
        let depth: Int
    }

    private func rows(_ comments: [HackerNews.Comment], depth: Int = 0) -> [Row] {
        comments.flatMap { comment in
            [Row(comment: comment, depth: depth)] + (folded.contains(comment.id) ? [] : rows(comment.replies, depth: depth + 1))
        }
    }

    static func attributed(_ html: String) -> AttributedString {
        let said = HackerNews.markdown(html)
        return (try? AttributedString(markdown: said, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)))
            ?? AttributedString(said)
    }
}

private struct CommentRow: View {
    let comment: HackerNews.Comment
    let depth: Int
    let folded: Bool
    let fold: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            ForEach(0..<min(depth, 6), id: \.self) { _ in
                Rectangle().fill(.quaternary).frame(width: 2)
            }
            VStack(alignment: .leading, spacing: 6) {
                Button(action: fold) {
                    HStack(spacing: 6) {
                        Text(comment.item.by ?? "Someone").font(.footnote.weight(.semibold))
                        if let posted = comment.item.posted {
                            Text(posted.formatted(.relative(presentation: .named))).font(.footnote).foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 0)
                        if folded, comment.count > 1 {
                            Text(comment.count - 1 == 1 ? "1 reply hidden" : "\(comment.count - 1) replies hidden")
                                .font(.footnote).foregroundStyle(.secondary)
                        }
                        Image(systemName: folded ? "chevron.down" : "chevron.up")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.tertiary)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(folded ? "Show the replies to \(comment.item.by ?? "this comment")" : "Hide the replies to \(comment.item.by ?? "this comment")")

                if !folded, let text = comment.item.text {
                    Text(StoryView.attributed(text)).font(.callout)
                }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}
#endif
