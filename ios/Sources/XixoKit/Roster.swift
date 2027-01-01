import Foundation
import Masks

public struct Login: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public var origin: URL
    public var person: String?

    public init(id: String = UUID().uuidString, origin: URL, person: String? = nil) {
        self.id = id
        self.origin = origin
        self.person = person
    }

    public var name: String { Address.display(origin) }
}

public struct Roster: Sendable {
    let vaults: Vaults

    public init(vaults: Vaults = .keychain) {
        self.vaults = vaults
    }

    public var parked: [Login] {
        (try? vaults.roster.read()).flatMap { try? Masks.JSON.decoder.decode([Login].self, from: $0) } ?? []
    }

    public func park(person: String? = nil) throws {
        guard let site = Connection.site(in: vaults), let session = try vaults.masks.read(), let origin = try vaults.origin.read() else { return }

        let login = Login(origin: site.origin, person: person)
        try vaults.parked("masks \(login.id)").write(session)
        try vaults.parked("origin \(login.id)").write(origin)
        for old in parked where old.origin == site.origin { try drop(old) }
        try keep(parked + [login])
        vaults.erase()
    }

    public func resume(_ login: Login) throws {
        guard let session = try vaults.parked("masks \(login.id)").read(), let origin = try vaults.parked("origin \(login.id)").read() else {
            try drop(login)
            throw XixoError.loginGone(login.origin)
        }

        try vaults.masks.write(session)
        try vaults.origin.write(origin)
        try drop(login)
    }

    public func drop(_ login: Login) throws {
        try keep(parked.filter { $0.id != login.id })
        try? vaults.parked("masks \(login.id)").erase()
        try? vaults.parked("origin \(login.id)").erase()
    }

    private func keep(_ logins: [Login]) throws {
        try vaults.roster.write(try Masks.JSON.encoder.encode(logins))
    }
}
