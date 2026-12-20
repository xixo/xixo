import SwiftUI
import Masks
import XixoKit

struct RowCell: View {
    let row: Row
    let connection: Connection

    var body: some View {
        if let email = row.email {
            EmailCell(row: row, email: email)
        } else {
            plain
        }
    }

    private var plain: some View {
        HStack(alignment: .center, spacing: 12) {
            Thumbnail(row: row, connection: connection)

            VStack(alignment: .leading, spacing: 3) {
                Text(row.shown)
                    .font(.body.weight(.medium))
                    .lineLimit(2)

                if let summary = row.summary, !summary.isEmpty {
                    Text(summary)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }

                Text("\(row.kind == .mime ? row.key : row.look.name) · \(row.createdAt.formatted(.relative(presentation: .named, unitsStyle: .abbreviated)))")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
            }
        }
        .padding(.vertical, 2)
    }
}
