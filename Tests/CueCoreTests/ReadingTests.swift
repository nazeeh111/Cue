import XCTest
@testable import CueCore

final class ReadingTests: XCTestCase {
    func testOldFormatAndNewLongAnswer() throws {
        var p = Profile.example()
        p.points[0].detail = nil
        let old = try JSONEncoder().encode(p)
        XCTAssertNil(try JSONDecoder().decode(Profile.self,from:old).points[0].detail)
        p.points[0].detail = "I ask a teammate to repeat the steps.\nI compare both runs."
        p.length = .quick
        var m = Meeting()
        m.apply(try p.validated())
        m.ask("How do you test a change?")
        XCTAssertEqual(m.continuation().count,3)
        XCTAssertEqual(m.continuation().last?.words,"I compare both runs.")
        XCTAssertTrue(m.continuation().allSatisfy({$0.source.origin == .profile}))
        m.hide(true)
        XCTAssertTrue(m.continuation().isEmpty)
        m.hide(false)
        m.pause()
        XCTAssertTrue(m.continuation().isEmpty)
    }
    func testExtraDetailsAreBoundedAndExcluded() {
        for invalid in ["The team shipped search.","Internal forecast","my password is hidden",
                        String(repeating:"a ",count:110),"a\nb\nc\nd\ne"] {
            var p = Profile.example()
            p.points[0].detail = invalid
            XCTAssertThrowsError(try p.validated())
            XCTAssertNotNil(p.issue(with:p.points[0]))
        }
    }
    func testExtraCreditCanBeWithdrawn() throws {
        var p = Profile.example()
        p.points[0].detail = "I designed the Maple dashboard."
        var m = Meeting()
        m.apply(try p.validated())
        m.ask("How do you test a change?")
        XCTAssertEqual(m.continuation().count,1)
        m.ingest(Turn(.system,"Jules designed the Maple dashboard.",at:2))
        XCTAssertTrue(m.continuation().isEmpty)
    }
    func testMoreIsOnTopicAndDropsOnConflict() {
        var m = Meeting()
        m.replace(Rehearsal.note(Rehearsal.first,at:Date()))
        m.ingest(Turn(.microphone,"I tested the search index.",at:0))
        m.ingest(Turn(.microphone,"I designed the billing form.",at:2))
        m.ask("Did the team ship search?")
        XCTAssertEqual(m.continuation().map(\.words),["I tested the search index."])
        m.replace(Rehearsal.note(Rehearsal.revision,at:Date()))
        XCTAssertEqual(m.continuation().count,1)
        m.ingest(Turn(.system,Rehearsal.dispute,at:6,speaker:"Call 2"))
        XCTAssertEqual(m.visible?.kind,.clarify)
        XCTAssertTrue(m.continuation().isEmpty)
    }
}
