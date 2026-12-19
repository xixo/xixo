import Foundation
import Testing
@testable import XixoKit

@Suite struct AsksTests {
    static func types(_ json: String) throws -> [Operations.TypesResult.Count] {
        try GraphQLJSON.decoder.decode(Operations.TypesResult.self, from: Data(json.utf8)).withoutAsks
    }

    @Test func theCountOfNotesLeavesOutAsks() throws {
        let counted = try Self.types(#"{"types":[{"type":"xixo:note","count":20},{"type":"xixo:file","count":9}],"notes":{"total":2}}"#)

        #expect(counted.map(\.count) == [2, 9])
    }

    @Test func asksAreListedOnTheirOwn() {
        #expect(Operations.asks.document.contains("asked: true"))
        #expect(Operations.catalog.document.contains("asked: false"))
    }
}
