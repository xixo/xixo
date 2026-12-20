import Foundation
import Masks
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
    public private(set) var busy = false
    var section: Screen = .catalog
    var pending: Route?
    var question: String?
    public var failure: String?

    let transport: Transport
    let vaults: Vaults

    public init(transport: Transport = URLSessionTransport(), vaults: Vaults = .keychain) {
        UserDefaults.standard.removeObject(forKey: "searched")
        self.transport = transport
        self.vaults = vaults
    }

    public func restore() {
        stage = Connection.restore(transport: transport, vaults: vaults).map { .signedIn($0) } ?? .signedOut
        Trace.log("restore -> \(stage)")
    }

    func sendReports() async {
        guard case .signedIn(let connection) = stage else { return }
        try? await Task.sleep(for: .seconds(5))
        if !Task.isCancelled { await Reports.shared.send(through: connection) }
    }

    func gain(_ scopes: [String], reason: String) async -> String? {
        guard case .signedIn(let connection) = stage, !busy else { return nil }
        busy = true
        defer { busy = false }

        do {
            try await connection.gain(scopes, reason: reason, approvals: BiometricApprover.available) { upgrade in
                try await WebAuthentication.signIn(at: upgrade.url, callbackScheme: SignIn.scheme, ephemeral: upgrade.carriesSession)
            }
            return nil
        } catch MasksError.signInCancelled, MasksError.approvalCancelled {
            return nil
        } catch MasksError.scopesRefused {
            return scopes.contains(SignIn.administratorScope)
                ? "This account is not an administrator. Ask an administrator of this xixo to make it one."
                : "This account cannot have that permission. Ask an administrator of this xixo."
        } catch {
            Trace.log("gain failed \(error)")
            return failed(error)
        }
    }

    public func signIn(address: String) async {
        busy = true
        failure = nil
        defer { busy = false }

        let signIn = SignIn(transport: transport, vaults: vaults)

        do {
            Trace.log("signIn begin \(address)")
            let pending = try await signIn.begin(address: address, clientName: Self.clientName, approvals: BiometricApprover.available)
            Trace.log("signIn pending \(pending.url.host() ?? "")")
            let callback: URL

            do {
                callback = try await WebAuthentication.signIn(at: pending.url, callbackScheme: SignIn.scheme)
            } catch {
                await signIn.abandon(pending)
                throw error
            }

            Trace.log("signIn callback received")
            let connection = try await signIn.finish(pending, callback: callback)
            stage = .signedIn(connection)
            Trace.log("signIn finished")
            try? await connection.session.enrollApproval(reason: "Approve new permissions for xixo on this device")
        } catch MasksError.signInCancelled {
            Trace.log("signIn cancelled")
            failure = nil
        } catch {
            Trace.log("signIn failed \(error)")
            failure = error.localizedDescription
        }
    }

    public func signOut() async {
        busy = true
        defer { busy = false }

        Music.shared.stop()
        if case .signedIn(let connection) = stage { await connection.signOut() }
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
