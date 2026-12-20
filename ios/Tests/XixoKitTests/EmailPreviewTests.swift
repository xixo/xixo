import Foundation
import Testing
@testable import XixoKit

struct EmailPreviewTests {
    private func email(_ sender: String?, _ address: String?) -> Row.Email {
        Row.Email(sender: sender, senderAddress: address, subject: nil, sentAt: nil, opening: nil, attachments: 0, messages: 1)
    }

    @Test func initialsComeFromTheFirstAndLastName() {
        #expect(email("Ash Park", "ash@example.invalid").initials == "AP")
        #expect(email("Bea Lin Ortiz", nil).initials == "BO")
        #expect(email("ash", nil).initials == "A")
    }

    @Test func anAddressAloneStillGivesInitials() {
        #expect(email(nil, "ash.park@example.invalid").initials == "AP")
        #expect(email(nil, nil).initials == "?")
        #expect(email(nil, nil).from == "Unknown sender")
    }

    @Test func aRowDecodesItsEmail() throws {
        let json = """
        {"id":"1","type":"xixo:file","key":"a.eml","title":null,"mime":"message/rfc822","summary":null,
         "thumbnailUrl":null,"staged":false,"analyzedAt":null,"unsummarized":null,"createdAt":"2026-12-20T10:00:00Z",
         "parent":null,"email":{"sender":"Ash","senderAddress":"ash@example.invalid","subject":"Roof",
         "sentAt":"2026-03-17T10:00:00Z","opening":"Thursday works.","attachments":2,"messages":3}}
        """
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let row = try decoder.decode(Row.self, from: Data(json.utf8))

        #expect(row.email?.subject == "Roof")
        #expect(row.email?.messages == 3)
    }
}
