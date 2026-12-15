import XCTest
@testable import CueCore

final class BoundaryTests: XCTestCase {
    func testARecoveryCannotReintroduceAnOlderRevision() {
        var m = Meeting()
        let now = Date()
        let old = Rehearsal.note(Rehearsal.first,at:now.addingTimeInterval(-90))
        let recent = Rehearsal.note(Rehearsal.revision,at:now)
        XCTAssertTrue(m.replace(recent))
        m.ask("What did the team ship?")
        XCTAssertNotNil(m.visible)
        m.unavailable(recent.key)
        XCTAssertNil(m.visible)
        XCTAssertTrue(m.documents.isEmpty && m.claims.isEmpty)
        XCTAssertFalse(m.replace(old))
        XCTAssertFalse(m.replace(old))
        XCTAssertTrue(m.replace(recent))
        m.forget(recent.key)
        XCTAssertFalse(m.replace(recent))
        m.reselect(recent.key)
        XCTAssertTrue(m.replace(old))
    }
    func testRemoteAdverbDoesNotTurnIntoPersonalCredit() {
        for text in ["I personally designed Atlas.","I just designed Atlas.","I actually designed Atlas."] {
            var m = Meeting()
            m.ingest(Turn(.system,text,at:1,speaker:"Elena"))
            m.ask("Who designed Atlas?")
            XCTAssertEqual(m.reply?.words,"Elena designed Atlas.")
            m.ask("What did you design?",force:true)
            XCTAssertEqual(m.reply?.kind,.clarify)
        }
        var m = Meeting()
        m.ingest(Turn(.microphone,"I personally designed Atlas.",at:1))
        m.ingest(Turn(.system,"Can you describe what I designed for Atlas?",at:5))
        XCTAssertEqual(m.reply?.kind,.clarify)
        m.ingest(Turn(.system,"Who designed Atlas?",at:7),at:Date().addingTimeInterval(6))
        XCTAssertEqual(m.reply?.words,"I designed Atlas.")
    }
    func testAnUnscopedDateCorrectionIsAWarningOnly() {
        let now = Date()
        var m = Meeting()
        m.replace(Rehearsal.note(Rehearsal.first,at:now),at:now)
        m.ask("When did the team ship search?",at:now)
        m.ingest(Turn(.system,"Correction, Monday, not Friday.",at:2),at:now.addingTimeInterval(1))
        XCTAssertEqual(m.reply?.kind,.clarify)
        XCTAssertEqual(m.reply?.evidence.count,2)
        XCTAssertFalse(m.reply?.words.contains("Monday") == true)
        m.replace(Rehearsal.note(Rehearsal.revision,at:now.addingTimeInterval(3)),at:now.addingTimeInterval(3))
        XCTAssertEqual(m.reply?.kind,.correction)
        XCTAssertEqual(m.reply?.words,Rehearsal.revision)
        m.ask("What?",at:now.addingTimeInterval(12),force:true)
        XCTAssertEqual(m.reply?.kind,.clarify)
    }
    func testRemoteFirstPersonDoesNotPushAnInnerClaim() {
        var m = Meeting()
        m.ingest(Turn(.system,"I thought we shipped Atlas.",at:2))
        m.ask("Did Atlas ship?")
        XCTAssertEqual(m.visible?.kind,.clarify)
    }
}
