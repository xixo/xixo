import SwiftUI
import XixoKit

struct Initials: View {
    let letters: String
    let shade: Int
    var size: CGFloat = 44

    private static let tints: [Color] = [.blue, .indigo, .purple, .pink, .red, .orange, .brown, .green, .teal, .cyan]

    init(email: Row.Email, size: CGFloat = 44) {
        letters = email.initials
        shade = email.shade
        self.size = size
    }

    init(sender: Sender, size: CGFloat = 44) {
        letters = sender.initials
        shade = sender.shade
        self.size = size
    }

    var tint: Color { Self.tints[shade % Self.tints.count] }

    var body: some View {
        Text(letters)
            .font(.system(size: size * 0.38, weight: .semibold, design: .rounded))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(tint.gradient, in: Circle())
            .accessibilityHidden(true)
    }
}

struct EmailFacts: View {
    let row: Row
    let email: Row.Email

    var body: some View {
        HStack(spacing: 8) {
            if email.attachments > 0 {
                Label("\(email.attachments)", systemImage: "paperclip")
                    .accessibilityLabel(email.attachments == 1 ? "1 attachment" : "\(email.attachments) attachments")
            }
            if email.messages > 1 {
                Label("\(email.messages)", systemImage: "bubble.left.and.bubble.right")
                    .accessibilityLabel("\(email.messages) messages in the thread")
            }
            Text((email.sentAt ?? row.createdAt).formatted(.relative(presentation: .named, unitsStyle: .abbreviated)))
        }
        .labelStyle(Tight())
        .font(.caption)
        .foregroundStyle(.tertiary)
        .lineLimit(1)
    }

    private struct Tight: LabelStyle {
        func makeBody(configuration: Configuration) -> some View {
            HStack(spacing: 2) {
                configuration.icon.imageScale(.small)
                configuration.title.monospacedDigit()
            }
        }
    }
}

struct EmailCell: View {
    let row: Row
    let email: Row.Email

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            Initials(email: email)

            VStack(alignment: .leading, spacing: 2) {
                Text(email.from)
                    .font(.body.weight(.semibold))
                    .lineLimit(1)
                Text(email.subject ?? "No subject")
                    .font(.subheadline)
                    .lineLimit(1)
                if let gist = row.summary ?? email.opening, !gist.isEmpty {
                    Text(gist)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                EmailFacts(row: row, email: email)
            }
        }
        .padding(.vertical, 2)
    }
}

struct EmailTile: View {
    let row: Row
    let email: Row.Email

    var body: some View {
        let tint = row.look.tint

        Color.clear
            .aspectRatio(1, contentMode: .fit)
            .overlay {
                ZStack(alignment: .topLeading) {
                    tint.opacity(0.18)
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            Initials(email: email, size: 24)
                            Text(email.from)
                                .font(.caption.weight(.semibold))
                                .lineLimit(1)
                        }
                        Text(email.subject ?? "No subject")
                            .font(.subheadline.weight(.semibold))
                            .lineLimit(3)
                            .fixedSize(horizontal: false, vertical: true)
                        if let gist = row.summary ?? email.opening, !gist.isEmpty {
                            Text(gist)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(4)
                        }
                        Spacer(minLength: 0)
                        EmailFacts(row: row, email: email)
                            .font(.caption2)
                    }
                    .multilineTextAlignment(.leading)
                    .padding(10)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                }
            }
            .clipped()
            .contentShape(Rectangle())
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Email from \(email.from), \(email.subject ?? "no subject")")
    }
}

struct EmailHeading: View {
    let email: Row.Email
    let added: Date

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(email.subject ?? "No subject")
                .font(.title2.weight(.bold))
                .fixedSize(horizontal: false, vertical: true)

            if let author = email.author {
                NavigationLink(value: author) { who }.buttonStyle(.plain)
            } else {
                who
            }
        }
    }

    private var who: some View {
        HStack(spacing: 12) {
            Initials(email: email, size: 44)
            VStack(alignment: .leading, spacing: 2) {
                Text(email.from)
                    .font(.body.weight(.semibold))
                    .lineLimit(1)
                if let address = email.senderAddress, address != email.from {
                    Text(address)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 8)
            Text(sent)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .monospacedDigit()
                .lineLimit(1)
                .layoutPriority(1)
        }
        .contentShape(Rectangle())
    }

    private var sent: String {
        let date = email.sentAt ?? added
        if Calendar.current.isDateInToday(date) { return date.formatted(date: .omitted, time: .shortened) }
        if Calendar.current.isDate(date, equalTo: .now, toGranularity: .year) {
            return date.formatted(.dateTime.month(.abbreviated).day().hour().minute())
        }
        return date.formatted(date: .abbreviated, time: .omitted)
    }
}
