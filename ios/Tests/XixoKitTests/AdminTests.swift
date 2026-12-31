import Foundation
import Testing
import Masks
@testable import XixoKit

@Suite struct AdminTests {
    static let resource = """
    {"id":"7","type":"filesystem","key":"photos","name":null,"itemsCount":1200,"defaultStorage":true,"defaultInference":false,
     "syncInterval":3600,"nextSyncAt":"2026-12-14T01:00:00Z","syncedAt":"2026-12-14T00:00:00.123Z","syncing":false,"syncable":true,
     "checkedAt":null,"checkError":null,"healthy":true,"checking":false,"offline":false,"offlineHost":null,"needsConnect":false,
     "manageable":true,"changeable":true,"personal":false,"archivedAt":null,"machineId":"3","machine":null,
     "capabilities":["storage"],"defaultLargeFiles":false,"forOperators":true,"movable":false,"copyable":true,"via":"media",
     "connectUrl":null,"settings":{"folder":"/srv/photos","port":993,"ssl":true,"skip":["a","b"]},"heldCredentials":["password"]}
    """

    @Test func aMutationPayloadIsReadWhateverItsRootKey() throws {
        let data = Data("{\"checkResource\":{\"resource\":\(Self.resource)}}".utf8)

        let read = try GraphQLJSON.decoder.decode(Operations.ResourceResult.self, from: data)

        #expect(read.resource.id == "7")
        #expect(read.resource.shown == "photos")
        #expect(read.resource.trouble == nil)
        #expect(read.resource.syncedAt != nil)
    }

    @Test func aLockedResourceSaysHowFullItIsAndIsNotRemoved() throws {
        let locked = Self.resource.replacingOccurrences(
            of: "\"defaultLargeFiles\":false",
            with: "\"defaultLargeFiles\":false,\"locked\":true,\"byteLimit\":\"10737418240\",\"usedBytes\":\"1073741824\""
        )
        let read = try GraphQLJSON.decoder.decode(Resource.self, from: Data(locked.utf8))
        let plain = try GraphQLJSON.decoder.decode(Resource.self, from: Data(Self.resource.utf8))

        #expect(read.isLocked)
        #expect(read.usage == "1.07 GB of 10.74 GB")
        #expect(!read.removable(among: []))
        #expect(!plain.isLocked)
        #expect(plain.usage == nil)
    }

    @Test func troubleNamesTheFirstThingWrong() throws {
        let offline = Self.resource.replacingOccurrences(of: "\"offline\":false,\"offlineHost\":null", with: "\"offline\":true,\"offlineHost\":\"media\"")
        let read = try GraphQLJSON.decoder.decode(Resource.self, from: Data(offline.utf8))

        #expect(read.trouble == "media is offline")
    }

    @Test func aMachineThatIsAwaySaysWhenItWasLastSeen() throws {
        let away = Self.resource
            .replacingOccurrences(of: "\"checkError\":null", with: "\"checkError\":\"studio: xixo link was last heard from 2026-10-13T01:10:56Z\"")
            .replacingOccurrences(of: "\"machine\":null", with: """
            "machine":{"hostname":"studio","system":null,"model":null,"kind":"desktop","version":null,"release":null,"current":null,
             "updates":true,"updateState":"idle","connected":false,"seenAt":"2026-10-13T01:10:56Z","folders":[],"writable":[]}
            """)
        let read = try GraphQLJSON.decoder.decode(Resource.self, from: Data(away.utf8))
        let now = ISO8601DateFormatter().date(from: "2026-12-14T00:00:00Z")!

        #expect(read.trouble(at: now, locale: Locale(identifier: "en_US")) == "Not connected · last seen 2 months ago")
    }

    @Test func aCheckErrorReadsInPlainWords() {
        #expect(Resource.plain("box: the machine is not linked. Run the link-up command on it again")
            == "The machine isn't linked. Run the link-up command on it again")
        #expect(Resource.plain("photos: Errno::ECONNREFUSED") == "It didn't answer when xixo last checked")
    }

    @Test func aSettingShowsItsOptionsWithTheirUnit() {
        let pixels = Setting(key: "thumbnail_size", level: "shared", value: nil, defaultValue: "320", allowed: ["160", "320"],
                             label: "Thumbnail width", note: nil, unit: "px")
        let share = Setting(key: "animation_frame_share", level: "shared", value: "50", defaultValue: "100", allowed: ["50", "100"],
                            label: "Share", note: nil, unit: "%")
        let words = Setting(key: "catalog_view", level: "personal", value: nil, defaultValue: "list", allowed: ["list", "cards"],
                            label: "How the catalog opens", note: nil, unit: nil)

        #expect(pixels.chosen == "320")
        #expect(pixels.shown("160") == "160 px")
        #expect(share.chosen == "50")
        #expect(share.shown("50") == "50%")
        #expect(words.shown("cards") == "Cards")
    }

    @Test func theCatalogSettingSaysWhetherToShowAGrid() {
        func held(_ key: String, _ value: String?) -> Bool? {
            Setting(key: key, level: "personal", value: value, defaultValue: "list", allowed: ["list", "cards"],
                    label: "How the catalog opens", note: nil, unit: nil).showsGrid
        }

        #expect(held("catalog_view", "cards") == true)
        #expect(held("catalog_view", "list") == false)
        #expect(held("catalog_view", nil) == nil)
        #expect(held("setup_checklist", "cards") == nil)
        #expect(Setting.catalogView(grid: true) == "cards")
    }

    @Test func theServerBuildNamesItsVersionAndTheChecksThatFailed() throws {
        let data = Data("""
        {"version":"0.14.0+c589ffe","migrationNote":null,
         "checkedAfterUpdate":{"version":"0.14.0+c589ffe","finishedAt":"2026-12-13T23:24:29Z",
           "checks":[{"key":"database","ok":true,"says":"The database answered."},
                     {"key":"storage","ok":false,"says":"No storage takes drops."}]}}
        """.utf8)

        let read = try GraphQLJSON.decoder.decode(ServerBuild.self, from: data)

        #expect(read.version == "0.14.0+c589ffe")
        #expect(read.checkedAfterUpdate?.failed.map(\.key) == ["storage"])
    }

    @Test func theSettingsQueryAsksForNothingAboutTheBuild() {
        #expect(!Operations.settings.document.contains("serverBuild"))
        #expect(Operations.serverBuild.document.contains("serverBuild"))
    }

    @Test func signInAsksForTheSettingsScopesTheResourceLeavesOut() {
        let resource = ResourceMetadata(resource: URL(string: "https://xixo.example.com/mcp")!,
                                        authorizationServers: [URL(string: "https://id.example.com")!],
                                        scopesSupported: ["xixo:catalog:read", "xixo:settings:read"])

        let scopes = SignIn.scopes(for: resource)

        #expect(scopes.contains("xixo:catalog:read"))
        #expect(scopes.filter { $0 == "xixo:settings:read" }.count == 1)
        #expect(scopes.contains("xixo:settings:write"))
    }

    @Test func signInLeavesOutTheAdministratorScopeTheResourceOffers() {
        let resource = ResourceMetadata(resource: URL(string: "https://xixo.example.com/mcp")!,
                                        authorizationServers: [URL(string: "https://id.example.com")!],
                                        scopesSupported: ["xixo:catalog:read", "xixo:settings:read", "xixo:settings:write", "xixo:settings:admin"])

        #expect(!SignIn.scopes(for: resource).contains(SignIn.administratorScope))
    }
}
