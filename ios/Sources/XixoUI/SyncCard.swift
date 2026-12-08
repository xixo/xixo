#if os(iOS)
import SwiftUI

struct SyncCard: View {
    let sync: PhoneSync
    let retry: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            ring
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                Text(detail)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
            Spacer(minLength: 8)
            action
                .fixedSize()
                .buttonStyle(.bordered)
                .buttonBorderShape(.capsule)
                .controlSize(.small)
        }
        .padding(12)
        .background(.quaternary.opacity(0.6), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var fraction: Double {
        let done = Double(sync.ledger.done.count)
        let total = done + Double(sync.waiting)
        return total > 0 ? done / total : 0
    }

    private var symbol: String {
        if sync.moving { return "arrow.triangle.2.circlepath" }
        return sync.canSend ? "pause.fill" : "wifi.slash"
    }

    private var ring: some View {
        ZStack {
            Circle()
                .stroke(.quaternary, lineWidth: 4)
            Circle()
                .trim(from: 0, to: fraction)
                .stroke(Color.accentColor, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Image(systemName: symbol)
                .font(.caption.weight(.bold))
                .foregroundStyle(sync.moving ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.secondary))
                .symbolEffect(.rotate, isActive: sync.moving)
        }
        .frame(width: 36, height: 36)
        .animation(.easeOut, value: fraction)
    }

    private var title: String {
        if sync.moving { return "Syncing this phone" }
        return sync.waitingFor ?? "Sync paused"
    }

    private var detail: String {
        if !sync.moving, sync.canSend, let told = sync.ledger.lastTold { return told }

        var parts: [String] = []
        if sync.waiting > 0 { parts.append(sync.waiting == 1 ? "1 photo left" : "\(sync.waiting.formatted()) photos left") }
        if sync.memos > 0 { parts.append(sync.memos == 1 ? "1 voice memo left" : "\(sync.memos) voice memos left") }
        if parts.isEmpty { parts.append(sync.inFlight == 1 ? "Finishing 1 upload" : "Finishing \(sync.inFlight) uploads") }
        return parts.joined(separator: " · ")
    }

    @ViewBuilder
    private var action: some View {
        if !sync.canSend && !sync.cellular && sync.online {
            Button("Use cellular data") { sync.useCellular(true) }
        } else if !sync.moving && sync.canSend {
            Button("Sync now", action: retry)
        }
    }
}
#endif
