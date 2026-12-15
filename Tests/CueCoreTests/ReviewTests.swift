import XCTest
@testable import CueCore

final class ReviewTests: XCTestCase {
    let t = Date(timeIntervalSince1970:1_750_000_000)
    func testDenialIsNotAQuestion() {
        var m = Meeting()
        m.replace(Rehearsal.note("The team shipped Atlas.",at:t),at:t)
        m.ingest(Turn(.system,"We did not ship Atlas.",at:2),at:t)
        XCTAssertNil(m.reply)
        m.ask("Did Atlas ship?",at:t)
        XCTAssertEqual(m.reply?.kind,.clarify)
        XCTAssertEqual(m.reply?.evidence.count,2)
    }
    func testDistinctSubjects() {
        var m = Meeting()
        m.ingest(Turn(.system,"The team shipped Atlas mobile.",at:2),at:t)
        m.ingest(Turn(.system,"Correction, the team plans to ship Boreal mobile.",at:5),at:t)
        m.ask("Did Atlas mobile ship?",at:t)
        XCTAssertEqual(m.reply?.words,"The team shipped Atlas mobile.")
        m.ask("Did Boreal mobile ship?",at:t,force:true)
        XCTAssertEqual(m.reply?.words,"The team plans to ship Boreal mobile.")
        m.ask("Did Cedar mobile ship?",at:t,force:true)
        XCTAssertEqual(m.reply?.kind,.clarify)
    }
    func testExactRoleAndAction() {
        var m = Meeting()
        m.ingest(Turn(.microphone,"I built Atlas.",at:1),at:t)
        m.ask("What did you design for Atlas?",at:t)
        XCTAssertEqual(m.reply?.kind,.clarify)
        m.ingest(Turn(.microphone,"I shipped Atlas.",at:4),at:t)
        m.ask("What did you build and what did the team ship for Atlas?",at:t,force:true)
        XCTAssertEqual(m.reply?.kind,.clarify)
        m.ingest(Turn(.system,"The team shipped Atlas.",at:8),at:t)
        XCTAssertEqual(m.reply?.words,"I built Atlas. The team shipped Atlas.")
        XCTAssertEqual(m.reply?.evidence.count,2)
    }
    func testForgetAllVersions() {
        var m = Meeting()
        let a = Rehearsal.note("The team shipped Atlas.",at:t)
        m.replace(a,at:t)
        m.ask("Did Atlas ship?",at:t)
        m.replace(Rehearsal.note("Nothing here.",at:t.addingTimeInterval(1)),at:t.addingTimeInterval(1))
        XCTAssertNotNil(m.reply?.prior.first)
        m.forget(a.key,at:t.addingTimeInterval(2))
        XCTAssertNil(m.reply)
        XCTAssertFalse(m.replace(a,at:t.addingTimeInterval(3)))
        m.reselect(a.key)
        XCTAssertTrue(m.replace(a,at:t.addingTimeInterval(4)))
    }
    func testRetentionWhileReading() {
        var m = Meeting()
        m.retention = 5
        m.hold(true)
        m.ingest(Turn(.microphone,"I started",at:0,final:false),at:t)
        m.ingest(Turn(.system,"Did Atlas ship?",at:0),at:t)
        m.hold(false)
        m.tick(at:t.addingTimeInterval(6))
        XCTAssertNil(m.reply)
        XCTAssertNil(m.pending)
        XCTAssertTrue(m.partials.isEmpty)
        m.ask("Did Atlas ship?",at:t.addingTimeInterval(7))
        m.hold(true)
        m.ask("Who built Boreal?",at:t.addingTimeInterval(10))
        m.hold(false)
        m.tick(at:t.addingTimeInterval(13))
        XCTAssertEqual(m.question,"Who built Boreal?")
    }
    func testDistinctCallers() {
        var m = Meeting()
        m.ingest(Turn(.system,"I designed Atlas.",at:1,speaker:"Call 1"),at:t)
        m.ingest(Turn(.system,"I built Atlas.",at:2,speaker:"Call 2"),at:t)
        m.ask("Who designed Atlas?",at:t)
        XCTAssertEqual(m.reply?.words,"Call 1 designed Atlas.")
        m.ask("Who built Atlas?",at:t,force:true)
        XCTAssertEqual(m.reply?.words,"Call 2 built Atlas.")
    }
}
