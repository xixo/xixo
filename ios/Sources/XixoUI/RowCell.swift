import SwiftUI
import Masks
import XixoKit

struct RowCell: View {
    let row: Row
    let connection: Connection

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Thumbnail(path: row.thumbnailUrl, connection: connection, fallback: row.kind.symbol)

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

                HStack(spacing: 6) {
                    Text(row.kind.label)
                    if let mime = row.mime {
                        Text("·")
                        Text(mime)
                    }
                }
                .font(.caption)
                .foregroundStyle(.tertiary)
                .lineLimit(1)
            }
        }
        .padding(.vertical, 4)
    }
}
