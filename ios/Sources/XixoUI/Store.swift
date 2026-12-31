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
    var choosing: Choosing?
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

    static let betweenSheets: Duration = .milliseconds(700)

    struct Choosing: Identifiable {
        let service: SignIn.Service
        let places: [SignIn.Place]

        var id: URL { service.origin }
    }

    public func signIn(address: String) async {
        let finder = SignIn(transport: transport)

        if let service = await finder.service(address: address) {
            await signIn(through: service, finder: finder)
        } else {
            await signIn(at: address, finder: finder)
        }
    }

    func signIn(to place: SignIn.Place, in service: SignIn.Service) async {
        choosing = nil
        let finder = SignIn(transport: transport)

        if let session = masks.session, service.resource != nil, await enter(place, in: service, session: session, finder: finder) { return }

        await masks.signOut()
        await signIn(at: service.address(of: place), username: service.username, finder: finder)
    }

    private func enter(_ place: SignIn.Place, in service: SignIn.Service, session: Session, finder: SignIn) async -> Bool {
        do {
            let found = try await finder.find(address: service.address(of: place))
            try await session.reach(found.resource.resource)
            hold(try Connection.open(found, session: session, vaults: vaults))
            Trace.log("signIn reached \(place.key)")
            return true
        } catch {
            Trace.log("signIn could not reach \(place.key): \(error.localizedDescription)")
            return false
        }
    }

    private func signIn(through service: SignIn.Service, finder: SignIn) async {
        guard let front = service.resource else { return await signInTwice(through: service, finder: finder) }

        var listed: [SignIn.Place] = []

        Trace.log("signIn through \(service.origin)")
        let session = await masks.signIn {
            SignInPlan(issuer: service.issuer, scopes: service.scopes, resource: front, loginHint: service.username, dpop: false,
                       clientName: Address.display(service.origin))
        } opened: { session in
            listed = try await finder.places(in: service, accessToken: try await session.accessToken())
            if listed.isEmpty { throw XixoError.noPlace(service.origin) }
        }

        guard session != nil else { return }

        if listed.count == 1 {
            await signIn(to: listed[0], in: service)
        } else {
            choosing = Choosing(service: service, places: listed)
        }
    }

    private func signInTwice(through service: SignIn.Service, finder: SignIn) async {
        var listed: [SignIn.Place]?

        Trace.log("signIn lists \(service.origin)")
        await masks.signIn {
            SignInPlan(issuer: service.issuer, scopes: SignIn.listingScopes, loginHint: service.username, dpop: false,
                       clientName: Address.display(service.origin))
        } opened: { session in
            listed = try await finder.places(in: service, accessToken: try await session.accessToken())
            throw MasksError.signInCancelled
        }

        guard let listed else { return }

        if listed.isEmpty {
            failure = XixoError.noPlace(service.origin).localizedDescription
        } else if listed.count == 1 {
            try? await Task.sleep(for: Self.betweenSheets)
            await signInBySheet(to: listed[0], in: service)
        } else {
            choosing = Choosing(service: service, places: listed)
        }
    }

    private func signInBySheet(to place: SignIn.Place, in service: SignIn.Service) async {
        await signIn(at: service.address(of: place), username: service.username, finder: SignIn(transport: transport))
    }

    private func signIn(at address: String, username: String? = nil, finder: SignIn) async {
        var found: SignIn.Found?

        Trace.log("signIn begin \(address)")
        let session = await masks.signIn {
            let site = try await finder.find(address: address)
            found = site
            return SignInPlan(issuer: site.issuer, scopes: site.scopes, resource: site.resource.resource, loginHint: site.username ?? username,
                              dpop: site.offersPasses, clientName: Address.display(site.origin))
        } opened: { session in
            if let found { hold(try Connection.open(found, session: session, vaults: vaults)) }
        }
        Trace.log(session == nil ? "signIn ended \(failure ?? "cancelled")" : "signIn finished")
    }

    public func signOut() async {
        Music.shared.stop()
        await masks.signOut()
        vaults.erase()
        AskHistory.save([])
        Reports.shared.forget()
        CatalogCache.forget()
        CategoryCards.forget()
        Shelf.forget()
        Plays.forget()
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
