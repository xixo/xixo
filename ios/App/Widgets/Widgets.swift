import AppIntents
import SwiftUI
import WidgetKit

enum Links {
    static let ask = URL(string: "xixo://ask")!
    static let scan = URL(string: "xixo://scan")!
    static let note = URL(string: "xixo://note")!
    static let photos = URL(string: "xixo://photos")!
}

@main
struct XixoWidgets: WidgetBundle {
    var body: some Widget {
        Actions()
        AskControl()
        ScanControl()
        NoteControl()
    }
}

struct Still: TimelineProvider {
    struct Entry: TimelineEntry {
        let date: Date
    }

    func placeholder(in context: Context) -> Entry { Entry(date: .now) }

    func getSnapshot(in context: Context, completion: @escaping (Entry) -> Void) {
        completion(Entry(date: .now))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<Entry>) -> Void) {
        completion(Timeline(entries: [Entry(date: .now)], policy: .never))
    }
}

struct Actions: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "network.xixo.app.actions", provider: Still()) { _ in
            ActionsView()
        }
        .configurationDisplayName("xixo")
        .description("Ask your catalog, scan a document, or add a note.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular])
    }
}

struct ActionsView: View {
    @Environment(\.widgetFamily) private var family

    var body: some View {
        content.containerBackground(for: .widget) { Color.clear }
    }

    @ViewBuilder
    private var content: some View {
        switch family {
        case .accessoryCircular:
            ZStack {
                AccessoryWidgetBackground()
                Image(systemName: "sparkles").font(.title2)
            }
            .widgetURL(Links.ask)
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 2) {
                Label("Ask xixo", systemImage: "sparkles").font(.headline)
                Text("Answers from what you keep").font(.caption).foregroundStyle(.secondary)
            }
            .widgetURL(Links.ask)
        case .systemMedium:
            HStack(spacing: 10) {
                tile("Ask", "sparkles", Links.ask)
                tile("Scan", "doc.viewfinder", Links.scan)
                tile("Note", "note.text", Links.note)
                tile("Photos", "photo.on.rectangle", Links.photos)
            }
        default:
            VStack(alignment: .leading, spacing: 8) {
                Image(systemName: "sparkles").font(.title)
                Spacer()
                Text("Ask xixo").font(.headline)
                Text("Answers from what you keep").font(.caption).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .widgetURL(Links.ask)
        }
    }

    private func tile(_ title: String, _ symbol: String, _ url: URL) -> some View {
        Link(destination: url) {
            VStack(spacing: 6) {
                Image(systemName: symbol).font(.title2)
                Text(title).font(.caption.weight(.medium))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(.fill.tertiary, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
    }
}

struct AskControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "network.xixo.app.control.ask") {
            ControlWidgetButton(action: OpenURLIntent(Links.ask)) {
                Label("Ask xixo", systemImage: "sparkles")
            }
        }
        .displayName("Ask xixo")
    }
}

struct ScanControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "network.xixo.app.control.scan") {
            ControlWidgetButton(action: OpenURLIntent(Links.scan)) {
                Label("Scan to xixo", systemImage: "doc.viewfinder")
            }
        }
        .displayName("Scan to xixo")
    }
}

struct NoteControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "network.xixo.app.control.note") {
            ControlWidgetButton(action: OpenURLIntent(Links.note)) {
                Label("Note to xixo", systemImage: "note.text")
            }
        }
        .displayName("Note to xixo")
    }
}
