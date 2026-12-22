import SwiftUI
import XixoKit

struct Look {
    let name: String
    let symbol: String
    let tint: Color
    var badge: String?

    init(kind: Kind, mime: String?) {
        let mime = mime ?? ""

        switch kind {
        case .note: self = Look(name: "Note", symbol: "note.text", tint: .yellow)
        case .address: self = Look(name: "Link", symbol: "link", tint: .blue)
        case .tag: self = Look(name: "Tag", symbol: "tag", tint: .green)
        case .mime:
            let file = Look(kind: .file, mime: mime)
            self = Look(name: "Content type", symbol: file.symbol, tint: file.tint)
        case .other: self = Look(name: "Item", symbol: "circle.dashed", tint: .gray)
        case .file:
            if mime.hasPrefix("image/") {
                self = Look(name: "Photo", symbol: "photo", tint: .teal)
            } else if mime.hasPrefix("video/") {
                self = Look(name: "Video", symbol: "video", tint: .indigo, badge: "play.fill")
            } else if mime.hasPrefix("audio/") {
                self = Look(name: "Audio", symbol: "waveform", tint: .orange, badge: "waveform")
            } else if mime == "application/pdf" {
                self = Look(name: "PDF", symbol: "doc.richtext", tint: .red)
            } else if mime == "text/markdown" {
                self = Look(name: "Note", symbol: "note.text", tint: .yellow)
            } else if mime.hasPrefix("text/") {
                self = Look(name: "Text", symbol: "doc.plaintext", tint: .mint)
            } else if mime.contains("zip") || mime.contains("tar") || mime.contains("compressed") {
                self = Look(name: "Archive", symbol: "archivebox", tint: .brown)
            } else {
                self = Look(name: "File", symbol: "doc", tint: .gray)
            }
        }
    }

    static let podcast = Look(name: "Podcast", symbol: "mic", tint: .purple, badge: "mic.fill")

    static let todo = Look(name: "To do", symbol: "list.bullet.clipboard", tint: .cyan)

    private init(name: String, symbol: String, tint: Color, badge: String? = nil) {
        self.name = name
        self.symbol = symbol
        self.tint = tint
        self.badge = badge
    }
}

extension Row {
    var look: Look { episode == nil ? Look(kind: kind, mime: kind == .mime ? key : mime) : .podcast }
}

extension Feed {
    var look: Look { Look(kind: kind, mime: kind == .mime ? key : mime) }
}

struct Day: Identifiable {
    let id: Date
    let title: String?
    let rows: [Row]

    static func group(_ rows: [Row], sent: Bool = false, calendar: Calendar = .current) -> [Day] {
        var days: [Day] = []
        var current: (start: Date, rows: [Row])?

        for row in rows {
            let start = calendar.startOfDay(for: (sent ? row.email?.sentAt : nil) ?? row.createdAt)
            if current?.start == start {
                current?.rows.append(row)
            } else {
                if let current { days.append(Day(id: current.start, title: named(current.start, calendar: calendar), rows: current.rows)) }
                current = (start, [row])
            }
        }
        if let current { days.append(Day(id: current.start, title: named(current.start, calendar: calendar), rows: current.rows)) }

        return days
    }

    static func named(_ day: Date, calendar: Calendar) -> String {
        if calendar.isDateInToday(day) { return "Today" }
        if calendar.isDateInYesterday(day) { return "Yesterday" }
        if let days = calendar.dateComponents([.day], from: day, to: calendar.startOfDay(for: .now)).day, days < 7 {
            return day.formatted(.dateTime.weekday(.wide))
        }
        if calendar.isDate(day, equalTo: .now, toGranularity: .year) {
            return day.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
        }
        return day.formatted(.dateTime.month(.abbreviated).day().year())
    }
}

struct DayHeader: View {
    let title: String

    var body: some View {
        Text(title)
            .font(.headline)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 16)
            .padding(.top, 18)
            .padding(.bottom, 6)
    }
}

struct Poster: View {
    let title: String
    let look: Look
    var compact = false

    var body: some View {
        ZStack(alignment: .topLeading) {
            look.tint.opacity(0.18)

            if compact {
                Image(systemName: look.symbol)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(look.tint)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    Image(systemName: look.symbol)
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(look.tint)
                    Spacer(minLength: 6)
                    Text(title)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(3)
                        .multilineTextAlignment(.leading)
                }
                .padding(10)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
        }
    }
}

enum Family {
    private static let names: [String: String] = [
        "image": "Photos", "video": "Videos", "audio": "Audio", "pdf": "PDFs", "doc": "Documents",
        "xlsx": "Spreadsheets", "email": "Email", "calendar": "Calendars", "contact": "Contacts",
        "pkpass": "Passes", "page": "Pages", "data": "Data files", "text": "Text", "file": "Other files",
    ]

    static func named(_ key: String) -> String {
        names[key] ?? key.prefix(1).uppercased() + key.dropFirst()
    }
}
