import Testing
@testable import XixoKit

@Suite struct ContentTypeNameTests {
    @Test func aKnownTypeHasItsOwnName() {
        #expect(ContentTypeName.named("audio/ogg") == "OGG audio")
        #expect(ContentTypeName.named("application/vnd.oasis.opendocument.text") == "OpenDocument text")
        #expect(ContentTypeName.named("Application/PDF") == "PDF")
    }

    @Test func anUnknownTypeReadsAsItsSubtypeAndFamily() {
        #expect(ContentTypeName.named("audio/x-aiff") == "AIFF audio")
        #expect(ContentTypeName.named("image/vnd.adobe.photoshop") == "PHOTOSHOP image")
        #expect(ContentTypeName.named("application/x-sqlite3") == "SQLITE3 file")
        #expect(ContentTypeName.named("application/ld+json") == "LD file")
    }

    @Test func somethingThatIsNotAMimeTypeIsLeftAlone() {
        #expect(ContentTypeName.named("plain") == "plain")
    }
}
