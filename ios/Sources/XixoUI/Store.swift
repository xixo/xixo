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

    private(set) var masks: SignInStore
    private(set) var site: Site?
    private(set) var logins: [Login] = []
    private(set) var switching = false
    private(set) var waiting: Waiting?
    var told: String?

    var roster: Roster { Roster(vaults: vaults) }
    var adding: Bool { if case .signedOut = stage { !logins.isEmpty } else { false } }
    let transport: Transport
    let vaults: Vaults

    public init(transport: Transport = URLSessionTransport(), vaults: Vaults = .keychain) {
        UserDefaults.standard.removeObject(forKey: "searched")
        self.transport = transport
        self.vaults = vaults
        masks = Self.masks(transport: transport, vaults: vaults)
    }

    private static func masks(transport: Transport, vaults: Vaults) -> SignInStore {
        SignInStore(app: "xixo", clientName: clientName, redirectURI: SignIn.redirectURI, transport: transport, vault: vaults.masks)
    }

    public func restore() {
        if masks.session == nil { masks.restore() }
        logins = roster.parked
        if let site = Connection.site(in: vaults), let session = masks.session {
            hold(Connection(origin: site.origin, session: session, vaults: vaults))
        } else {
            vaults.erase()
            site = nil
            stage = .signedOut
        }
        Trace.log("restore -> \(stage)")
    }

    private func hold(_ connection: Connection) {
        waiting = nil
        #if os(iOS)
        PhoneSync.shared.attach(connection)
        #endif
        site = Connection.site(in: vaults)
        logins = roster.parked
        stage = .signedIn(connection)
        Task { await connection.protect(transport: transport) }
    }

    func sendReports() async {
        guard case .signedIn(let connection) = stage else { return }
        try? await Task.sleep(for: .seconds(5))
        if !Task.isCancelled { await Reports.shared.send(through: connection) }
    }

    static let betweenSheets: Duration = .milliseconds(700)

    struct Waiting {
        let service: SignIn.Service
        var invited: [SignIn.Place]

        var name: String { Address.display(service.origin) }
    }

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
            let places = (try? await finder.places(in: service, session: session)) ?? site?.places ?? [place]
            forgetPlace()
            hold(try Connection.open(found, session: session, vaults: vaults, service: service, places: places))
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
        }

        guard let session else { return }

        if listed.isEmpty {
            waiting = Waiting(service: service, invited: (try? await finder.invitations(in: service, session: session)) ?? [])
        } else if listed.count == 1 {
            await signIn(to: listed[0], in: service)
        } else {
            choosing = Choosing(service: service, places: listed)
        }
    }

    func look() async {
        guard let held = waiting, let session = masks.session else { return }

        let finder = SignIn(transport: transport)
        guard let listed = try? await finder.places(in: held.service, session: session) else { return }

        if listed.isEmpty {
            waiting?.invited = (try? await finder.invitations(in: held.service, session: session)) ?? held.invited
        } else if listed.count == 1 {
            await signIn(to: listed[0], in: held.service)
        } else {
            choosing = Choosing(service: held.service, places: listed)
        }
    }

    func found(name: String, code: String) async -> String? {
        guard let held = waiting, let session = masks.session else { return nil }

        do {
            let place = try await SignIn(transport: transport).found(name: name, code: held.service.asksForCode ? code : nil,
                                                                     in: held.service, session: session)
            await signIn(to: place, in: held.service)
            return nil
        } catch {
            return error.localizedDescription
        }
    }

    func leave() async {
        waiting = nil
        await masks.signOut()
        restore()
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

    func refresh() async {
        logins = roster.parked
        guard case .signedIn(let connection) = stage, let site, let service = site.service,
              let places = try? await SignIn(transport: transport).places(in: service, session: connection.session), places != site.places
        else { return }

        let kept = Site(origin: site.origin, service: service, places: places)
        if let data = try? Masks.JSON.encoder.encode(kept) { try? vaults.origin.write(data) }
        self.site = kept
    }

    func open(_ place: SignIn.Place) async {
        guard !switching, case .signedIn(let connection) = stage, let service = site?.service else { return }
        switching = true
        defer { switching = false }

        if await !enter(place, in: service, session: connection.session, finder: SignIn(transport: transport)) {
            told = "\(place.name) asks for its own sign-in. Add it with its address, \(Address.display(URL(string: service.address(of: place)) ?? service.origin))."
        }
    }

    func open(_ login: Login) async {
        guard !switching else { return }
        switching = true
        defer { switching = false }

        do {
            try park()
            try roster.resume(login)
        } catch {
            told = error.localizedDescription
        }
        masks = Self.masks(transport: transport, vaults: vaults)
        restore()
    }

    func add() {
        guard !switching else { return }

        do {
            try park()
        } catch {
            told = error.localizedDescription
            return
        }
        masks = Self.masks(transport: transport, vaults: vaults)
        restore()
    }

    private func park() throws {
        guard case .signedIn = stage else { return }
        try roster.park(person: masks.person?.shown)
        forgetPlace()
    }

    private func forgetPlace() {
        Music.shared.stop()
        AskHistory.save([])
        Reports.shared.forget()
        CatalogCache.forget()
        CategoryCards.forget()
        Shelf.forget()
        Plays.forget()
        Task { await Images.shared.forget() }
        #if os(iOS)
        Spotlight.forget()
        PhoneSync.shared.away()
        #endif
    }

    public func signOut() async {
        let left = site?.origin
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
        PhoneSync.shared.forget(at: left)
        #endif

        site = nil
        if let next = roster.parked.last {
            await open(next)
        } else {
            stage = .signedOut
        }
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
        if case .signedIn(let connection) = stage { PhoneSync.shared.attach(connection) }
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
