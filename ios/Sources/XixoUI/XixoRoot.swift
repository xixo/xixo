import SwiftUI
#if os(iOS)
import CoreSpotlight
#endif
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
                TabView(selection: Bindable(store).section) {
                    Tab("Catalog", systemImage: "square.grid.2x2", value: Screen.catalog) {
                        CatalogView(connection: connection)
                    }
                    Tab("Ask", systemImage: "sparkles", value: Screen.ask) {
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
        .onOpenURL { store.open($0) }
        #if os(iOS)
        .onChange(of: Launch.shared.route, initial: true) { _, route in
            guard let route else { return }
            Launch.shared.route = nil
            store.open(route.url)
        }
        .onContinueUserActivity(CSSearchableItemActionType) { activity in
            if let id = activity.userInfo?[CSSearchableItemActivityIdentifier] as? String {
                store.open(Route.item(id).url)
            }
        }
        #endif
        #if os(iOS)
        .onChange(of: scenePhase) { _, phase in
            if phase == .active, case .signedIn(let connection) = store.stage {
                Task { await PhotoBackup.shared.sync(connection: connection) }
            }
        }
        #endif
    }
}
