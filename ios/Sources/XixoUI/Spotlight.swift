#if os(iOS)
import CoreSpotlight
import UniformTypeIdentifiers
import XixoKit

enum Spotlight {
    static let domain = "network.xixo.app.items"

    static func index(_ rows: [Row]) {
        let items = rows.map { row in
            let attributes = CSSearchableItemAttributeSet(contentType: .content)
            attributes.title = row.shown
            attributes.contentDescription = row.summary ?? row.kind.label
            attributes.keywords = [row.kind.label, row.mime].compactMap { $0 }
            attributes.contentURL = Route.item(row.id).url
            return CSSearchableItem(uniqueIdentifier: row.id, domainIdentifier: domain, attributeSet: attributes)
        }

        guard !items.isEmpty else { return }
        CSSearchableIndex.default().indexSearchableItems(items)
    }

    static func forget() {
        CSSearchableIndex.default().deleteSearchableItems(withDomainIdentifiers: [domain])
    }
}
#endif
