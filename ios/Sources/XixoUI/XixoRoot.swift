import SwiftUI
import Masks
import XixoKit

public struct XixoRoot: View {
    @State private var store: Store

    public init(store: Store = Store()) {
        _store = State(initialValue: store)
    }

    public var body: some View {
        Group {
            switch store.stage {
            case .loading:
                ProgressView()
            case .signedOut:
                ConnectView()
            case .signedIn(let connection):
                CatalogView(connection: connection)
                    .id(ObjectIdentifier(connection))
            }
        }
        .environment(store)
        .task { store.restore() }
    }
}
