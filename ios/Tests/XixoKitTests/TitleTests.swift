import Testing
@testable import XixoKit

struct TitleTests {
    @Test func dropsAShortFileEnding() {
        #expect(Title.withoutEnding("Band practice, take 3.m4a") == "Band practice, take 3")
        #expect(Title.withoutEnding("report.pdf") == "report")
        #expect(Title.withoutEnding("archive.tar.gz") == "archive.tar")
    }

    @Test func keepsWhatIsNotAnEnding() {
        #expect(Title.withoutEnding(".bashrc") == ".bashrc")
        #expect(Title.withoutEnding("Meeting v2.1 notes") == "Meeting v2.1 notes")
        #expect(Title.withoutEnding("Garden plan for the spring") == "Garden plan for the spring")
        #expect(Title.withoutEnding("Version 1.") == "Version 1.")
        #expect(Title.withoutEnding("draft.backup2026") == "draft.backup2026")
    }
}
