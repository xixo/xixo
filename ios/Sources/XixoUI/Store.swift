import Foundation
import Masks
import MasksUI
import Observation
import XixoKit
#if canImport(UIKit)
import UIKit
#endif

@MainActor
@Observable
public final class Store {
    public enum Stage {
        case loading
        case signedOut
        case signedIn(Connection)
    }

    public private(set) var stage: Stage = .loading
    public var busy: Bool { masks.busy }
    var section: Screen = .catalog
    var pending: Route?
    var question: String?
    public var failure: String? {
        get { masks.failure }
        set { masks.failure = newValue }
    }

    let masks: SignInStore
    let transport: Transport
    let vaults: Vaults

    public init(transport: Transport = URLSessionTransport(), vaults: Vaults = .keychain) {
        UserDefaults.standard.removeObject(forKey: "searched")
        self.transport = transport
        self.vaults = vaults
        masks = SignInStore(app: "xixo", clientName: Self.clientName, redirectURI: SignIn.redirectURI, transport: transport, vault: vaults.masks)
    }

    public func restore() {
        if masks.session == nil { masks.restore() }
        if let site = Connection.site(in: vaults), let session = masks.session {
            hold(Connection(origin: site.origin, session: session, vaults: vaults))
        } else {
            vaults.erase()
            stage = .signedOut
        }
        Trace.log("restore -> \(stage)")
    }

    private func hold(_ connection: Connection) {
        stage = .signedIn(connection)
        Task { await connection.protect(transport: transport) }
    }

    func sendReports() async {
        guard case .signedIn(let connection) = stage else { return }
        try? await Task.sleep(for: .seconds(5))
        if !Task.isCancelled { await Reports.shared.send(through: connection) }
    }

    public func signIn(address: String) async {
        let finder = SignIn(transport: transport)
        var found: SignIn.Found?

        Trace.log("signIn begin \(address)")
        let session = await masks.signIn {
            let site = try await finder.find(address: address)
            found = site
            return SignInPlan(issuer: site.issuer, scopes: site.scopes, resource: site.resource.resource, loginHint: site.username,
                              dpop: site.offersPasses)
        }
        guard let session, let found else { return Trace.log("signIn ended \(failure ?? "cancelled")") }

        do {
            hold(try Connection.open(found, session: session, vaults: vaults))
            Trace.log("signIn finished")
        } catch {
            Trace.log("signIn failed \(error)")
            failure = error.localizedDescription
        }
    }

    public func signOut() async {
        Music.shared.stop()
        await masks.signOut()
        vaults.erase()
        AskHistory.save([])
        Reports.shared.forget()
        CatalogCache.forget()
        Shelf.forget()
        await Images.shared.forget()
        #if os(iOS)
        Spotlight.forget()
        PhoneSync.shared.forget()
        #endif

        stage = .signedOut
    }

    public func open(_ url: URL) {
        guard let route = Route(url: url) else { return }
        section = route == .ask ? .ask : .catalog
        pending = route
    }

    func ask(_ text: String) {
        question = text
        section = .ask
    }

    func take(_ route: Route) -> Bool {
        guard pending == route else { return false }
        pending = nil
        return true
    }

    public func syncPhone(retrying: Bool = false) async {
        #if os(iOS)
        if case .signedIn(let connection) = stage { PhoneSync.shared.connection = connection }
        if retrying { PhoneSync.shared.retry() }
        await PhoneSync.shared.sync()
        if UIApplication.shared.applicationState == .active { PhoneSync.shared.keepGoing() }
        #endif
    }

    public func lost() {
        stage = .signedOut
        failure = MasksError.signedOut.localizedDescription
    }

    func failed(_ error: Error) -> String? {
        if case MasksError.signedOut = error {
            lost()
            return nil
        }

        return error.localizedDescription
    }

    static var clientName: String {
        #if os(iOS)
        "xixo on iPhone"
        #elseif os(macOS)
        "xixo on Mac"
        #else
        "xixo"
        #endif
    }
}
