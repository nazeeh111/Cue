import XCTest
@testable import CueCore

final class EmphasisTests: XCTestCase {
    func testHighlightStaysOnTeamAfterSpokenCorrection() {
        var m = Meeting()
        let base = Date()
        m.ingest(Turn(.microphone,Rehearsal.contribution,at:0),at:base)
        m.replace(Rehearsal.note(Rehearsal.first,at:base),at:base)
        m.ask(Rehearsal.question,at:base)
        XCTAssertEqual(m.visible?.emphasis,[])
        let second = base.addingTimeInterval(1)
        m.replace(Rehearsal.note(Rehearsal.revision,at:second),at:second)
        XCTAssertEqual(m.visible?.emphasis,[Rehearsal.revision])
        m.ingest(Turn(.system,"The team shipped search yesterday.",at:4,speaker:"Call 1"),at:base.addingTimeInterval(4))
        XCTAssertEqual(m.visible?.kind,.clarify)
        XCTAssertEqual(m.visible?.emphasis,[])
        m.ingest(Turn(.system,"Correction, the team plans to ship search on Monday.",at:8,speaker:"Call 1"),
                 at:base.addingTimeInterval(8))
        XCTAssertEqual(m.visible?.kind,.correction)
        XCTAssertEqual(m.visible?.words,Rehearsal.expected)
        XCTAssertEqual(m.visible?.emphasis,[Rehearsal.revision])
    }
}
