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
        .backgroundTask(.appRefresh(PhoneSync.refreshIdentifier)) {
            await store.syncPhone()
        }
        .backgroundTask(.urlSession(PhoneSync.sessionIdentifier)) {
            await withCheckedContinuation { done in
                Task { @MainActor in PhoneSync.shared.handleBackgroundEvents { done.resume() } }
            }
        }
        #endif
    }
}

public struct XixoRoot: View {
    let store: Store

    @Environment(\.scenePhase) private var scenePhase
    private let lock = AppLock.shared

    public init(store: Store) {
        self.store = store
    }

    private var signedIn: Bool {
        if case .signedIn = store.stage { true } else { false }
    }

    private var covered: Bool {
        signedIn && lock.on && (lock.locked || scenePhase != .active)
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
        #if !os(iOS)
        .overlay { if covered { LockCover(lock: lock, asleep: scenePhase != .active) } }
        #endif
        .environment(store)
        .task { store.restore() }
        .onChange(of: signedIn && scenePhase == .active, initial: true) { _, awake in
            if awake { Task { Trace.log("lock returned on=\(lock.on) locked=\(lock.locked)"); await lock.returned(); Trace.log("lock done locked=\(lock.locked) failure=\(lock.failure ?? "")") } }
        }
        #if os(iOS)
        .onChange(of: [covered, scenePhase != .active], initial: true) { _, state in
            LockWindow.shared.show(state[0], asleep: state[1])
        }
        #endif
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
            if phase == .background { lock.left() }
            if phase == .active, case .signedIn = store.stage {
                Task { Trace.log("syncPhone start"); await store.syncPhone(); Trace.log("syncPhone end") }
            }
        }
        #endif
    }
}
