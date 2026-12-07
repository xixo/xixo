import SwiftUI
import Masks
import XixoKit

public struct XixoScene: Scene {
    @State private var store = Store()

    public init() {}

    public var body: some Scene {
        WindowGroup {
            XixoRoot(store: store)
        }
        #if os(iOS)
        .backgroundTask(.appRefresh(PhotoBackup.taskIdentifier)) {
            await store.backUpPhotos()
        }
        .backgroundTask(.urlSession(PhotoBackup.sessionIdentifier)) {
            await withCheckedContinuation { done in
                Task { @MainActor in PhotoBackup.shared.handleBackgroundEvents { done.resume() } }
            }
        }
        #endif
    }
}

public struct XixoRoot: View {
    let store: Store

    @Environment(\.scenePhase) private var scenePhase

    public init(store: Store) {
        self.store = store
    }

    public var body: some View {
        Group {
            switch store.stage {
            case .loading:
                ProgressView()
            case .signedOut:
                ConnectView()
            case .signedIn(let connection):
                TabView {
                    Tab("Catalog", systemImage: "square.grid.2x2") {
                        CatalogView(connection: connection)
                    }
                    Tab("Ask", systemImage: "sparkles") {
                        NavigationStack {
                            AskView(connection: connection)
                        }
                    }
                }
                .id(ObjectIdentifier(connection))
            }
        }
        .environment(store)
        .task { store.restore() }
        #if os(iOS)
        .onChange(of: scenePhase) { _, phase in
            if phase == .active, case .signedIn(let connection) = store.stage {
                Task { await PhotoBackup.shared.sync(connection: connection) }
            }
        }
        #endif
    }
}
