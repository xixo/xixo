import Foundation
import Masks
import Testing
@testable import XixoKit

@Suite struct ConnectionTests {
    @Test func anOperationPostsItsDocumentWithTheBearer() async throws {
        let fake = Fake()
        fake.on("POST", "xixo.example.com/graphql") { _ in
            (200, ["data": ["search": ["hasMore": true, "nextCursor": "50", "total": 120, "nodes": [
                ["id": "7", "type": "xixo:file", "key": "README.md", "title": "README", "mime": "text/markdown",
                 "summary": "What it is", "thumbnailUrl": "/references/9/content", "staged": false,
                 "analyzedAt": "2026-12-06T10:00:00Z", "createdAt": "2026-12-01T09:30:15.250Z",
                 "parent": ["id": "3", "title": nil, "key": "docs.zip"]],
            ]]]])
        }
        let connection = Connection.example(fake)

        let result = try await connection.run(Operations.search, .init(query: "readme", limit: 50))

        let request = fake.requests(to: "/graphql")[0]
        #expect(request.url?.absoluteString == "https://xixo.example.com/graphql")
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer access-1")
        #expect(request.value(forHTTPHeaderField: "Content-Type") == "application/json")
        let body = Fake.json(request)
        #expect(body["operationName"] as? String == "Search")
        #expect((body["query"] as? String)?.contains("query Search(") == true)
        #expect((body["variables"] as? [String: Any])?["query"] as? String == "readme")
        #expect((body["variables"] as? [String: Any])?["limit"] as? Int == 50)

        #expect(result.search.total == 120)
        #expect(result.search.nextCursor == "50")
        let row = result.search.nodes[0]
        #expect(row.shown == "README")
        #expect(row.kind == .file)
        #expect(row.parent?.key == "docs.zip")
        #expect(row.createdAt.timeIntervalSince1970 == 1_796_117_415.25)
    }

    @Test func aCoverKeepsItsVersionAsAQuery() async throws {
        let fake = Fake()
        fake.on("GET", "xixo.example.com/albums/kob/cover") { _ in (200, Data("jpeg".utf8)) }
        let connection = Connection.example(fake)

        #expect(try await connection.data(at: "/albums/kob/cover?v=1797660758") == Data("jpeg".utf8))
        #expect(fake.requests(to: "/albums/kob/cover")[0].url?.absoluteString == "https://xixo.example.com/albums/kob/cover?v=1797660758")
        #expect(connection.url(at: "/references/9/content").absoluteString == "https://xixo.example.com/references/9/content")
        #expect(connection.url(at: "//other.example.com/a?b=c%20d").host() == "xixo.example.com")
    }

    @Test func listVariablesNameTheirKeysAsTheSchemaDoes() throws {
        let data = try GraphQLJSON.encoder.encode(Operations.ListVariables(types: ["xixo:note"], topLevel: true, after: "10", limit: 20))
        let json = try JSONSerialization.jsonObject(with: data) as? [String: Any]

        #expect(json?["topLevel"] as? Bool == true)
        #expect(json?["types"] as? [String] == ["xixo:note"])
        #expect(json?["after"] as? String == "10")
    }

    @Test func graphQLErrorsBecomeOneError() async {
        let fake = Fake()
        fake.on("POST", "xixo.example.com/graphql") { _ in
            (200, ["data": NSNull(), "errors": [["message": "this token may not read the catalog"], ["message": "and more"]]])
        }

        await #expect(throws: XixoError.graphQL(["this token may not read the catalog", "and more"])) {
            try await Connection.example(fake).run(Operations.types)
        }
    }

    @Test func aMissingFeedIsNil() async throws {
        let fake = Fake()
        fake.on("POST", "xixo.example.com/graphql") { _ in (200, ["data": ["feed": NSNull()]]) }

        #expect(try await Connection.example(fake).run(Operations.feed, .init(id: "404")).feed == nil)
    }

    @Test func contentIsFetchedWithTheBearerAndAnyType() async throws {
        let fake = Fake()
        fake.on("GET", "xixo.example.com/references/9/content") { _ in (200, Data([0x89, 0x50, 0x4E, 0x47])) }

        let data = try await Connection.example(fake).data(at: "/references/9/content")

        #expect(data.count == 4)
        let request = fake.requests(to: "/references/9/content")[0]
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer access-1")
        #expect(request.value(forHTTPHeaderField: "Accept") == "*/*")
    }

    @Test func aSecondRefusalErasesBothVaultsAndSignsOut() async throws {
        let fake = Fake()
        let vaults = Vaults.memory()
        try vaults.origin.write(Data("origin".utf8))
        try Account.example().store(in: vaults.masks)
        fake.on("POST", "id.example.com/token") { _ in (200, ["access_token": "access-2", "expires_in": 900]) }
        fake.on("POST", "xixo.example.com/graphql") { _ in (401, Data()) }

        await #expect(throws: MasksError.signedOut) {
            try await Connection.example(fake, vaults: vaults).run(Operations.types)
        }
        #expect(try vaults.origin.read() == nil)
        #expect(try vaults.masks.read() == nil)
    }

    @Test func signingOutRevokesUnregistersAndForgetsTheOrigin() async throws {
        let fake = Fake()
        let vaults = Vaults.memory()
        try vaults.origin.write(Data("origin".utf8))
        try Account.example().store(in: vaults.masks)
        fake.on("POST", "id.example.com/revoke") { _ in (200, Data()) }

        await Connection.example(fake, vaults: vaults).signOut()

        #expect(Fake.form(fake.requests(to: "/revoke")[0])["token"] == "refresh-1")
        #expect(fake.requests(to: "/register/client-1").count == 1)
        #expect(try vaults.origin.read() == nil)
        #expect(try vaults.masks.read() == nil)
    }

    @Test func aFeedGroupsItsDetails() throws {
        let json = """
        {"id":"1","type":"xixo:file","key":"a.jpg","title":null,"mime":"image/jpeg","summary":null,"thumbnailUrl":null,
         "staged":false,"analyzedAt":null,"unsummarized":"waiting for a model that reads images","createdAt":"2026-12-06T10:00:00Z",
         "note":null,"expiresAt":null,"asked":false,"connectedCount":0,"parent":null,"children":[],"thread":[],"tags":[],"mimes":[],
         "details":[{"group":"Photo","step":"exif","item":null,"label":"Camera","value":"X100"},
                    {"group":"File","step":"stat","item":null,"label":"Size","value":"2 MB"},
                    {"group":"Photo","step":"exif","item":null,"label":"Lens","value":"23mm"}],
         "references":[{"id":"9","role":"original","locatorKey":"/a.jpg","filename":"a.jpg","contentType":"image/jpeg","size":"2097152",
                        "contentUrl":"/references/9/content","thumbnailUrl":null,"hiresUrl":"/references/10/content","analyzedAt":null,"goneAt":null,
                        "resource":{"id":"2","key":"laptop","type":"machine"}}]}
        """
        let feed = try GraphQLJSON.decoder.decode(Feed.self, from: Data(json.utf8))

        #expect(feed.shown == "a")
        #expect(feed.groupedDetails.map(\.group) == ["Photo", "File"])
        #expect(feed.groupedDetails[0].details.map(\.label) == ["Camera", "Lens"])
        #expect(feed.original?.bytes == 2_097_152)
        #expect(feed.original?.hiresUrl == "/references/10/content")
    }
}

@Suite struct SharedTests {
    @Test func aRedirectToAnItemIsReadAsWhatLanded() {
        let kept = Shared(redirectedTo: "/items/42?shared=kept")
        #expect(kept.shared == "kept")
        #expect(kept.feedId == 42)
        #expect(!kept.failed)

        let files = Shared(redirectedTo: "/?shared=files&kept=2&twins=1&refused=0")
        #expect(files.shared == "files")
        #expect(files.feedId == nil)
        #expect(files.kept == 2)
        #expect(files.told == "2 kept, 1 already there.")

        #expect(Shared(redirectedTo: "/?shared=nothing").failed)
    }
}

@Suite struct MultipartTests {
    @Test func aStreamedBodyMatchesTheOneBuiltInMemory() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }

        let contents = Data((0..<3_000_000).map { UInt8($0 % 251) })
        let source = folder.appending(path: "photo.jpg")
        try contents.write(to: source)

        let fields = [Part(name: "path", value: "iPhone/Camera/2026-12/photo.jpg"), Part(name: "resource", value: "7")]
        let streamed = folder.appending(path: "body")
        try Multipart(parts: fields, boundary: "b").write(file: "file", filename: "photo.jpg", contentType: "image/jpeg", from: source, to: streamed)

        let built = Multipart(parts: fields + [Part(name: "file", filename: "photo.jpg", contentType: "image/jpeg", data: contents)], boundary: "b").body

        #expect(try Data(contentsOf: streamed) == built)
    }
}
