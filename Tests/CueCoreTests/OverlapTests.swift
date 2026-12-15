import XCTest
@testable import CueCore

final class OverlapTests: XCTestCase {
    func testDelayedMiddleTurnRecoversBothOverlapsInAllOrders() {
        let turns = [
            Turn(.system,"The team plans to ship on Monday.",at:11.5,duration:2.6,id:"a"),
            Turn(.microphone,"I designed the panel.",at:13.68,duration:2.34,id:"b"),
            Turn(.system,"Who designed the panel?",at:15.18,duration:1.74,id:"c")
        ]
        for order in [[0,1,2],[0,2,1],[1,0,2],[1,2,0],[2,0,1],[2,1,0]] {
            var meeting = Meeting()
            for index in order { meeting.ingest(turns[index]) }
            XCTAssertEqual(meeting.turns.map(\.id),["a","b","c"])
            XCTAssertEqual(meeting.turns.map(\.interruption),[false,true,true])
            XCTAssertEqual(meeting.interruptions,2)
            meeting.forgetTurn("b")
            XCTAssertEqual(meeting.turns.map(\.interruption),[false,false])
            XCTAssertEqual(meeting.interruptions,0)
        }
    }

    func testDurationRevisionAndSpeakerEditRelabelWithoutDuplicating() throws {
        var meeting = Meeting()
        meeting.ingest(Turn(.microphone,"One point.",at:1,duration:1.05,id:"a"))
        meeting.ingest(Turn(.system,"Another point.",at:2,duration:1,id:"b"))
        XCTAssertEqual(meeting.interruptions,0)
        for _ in 0..<2 {
            meeting.ingest(Turn(.microphone,"One point.",at:1,duration:1.42,id:"a"))
            XCTAssertEqual(meeting.interruptions,1)
        }
        try meeting.edit("b",text:"Another point.",channel:.microphone,speaker:"You")
        XCTAssertEqual(meeting.interruptions,0)
        XCTAssertFalse(meeting.turns.contains(where:\.interruption))
    }

    func testAdjustedQuestionLengthCannotRedisplayTheAnswer() {
        var meeting = Meeting()
        meeting.ingest(Turn(.microphone,Rehearsal.contribution,at:0))
        meeting.replace(Rehearsal.note(Rehearsal.first,at:Date()))
        meeting.ingest(Turn(.system,Rehearsal.question,at:4,duration:2,id:"question"))
        let first = meeting.visible, changes = meeting.changes
        XCTAssertNotNil(first)
        meeting.hold(true)
        meeting.ingest(Turn(.system,Rehearsal.question,at:4,duration:2.8,id:"question"))
        XCTAssertEqual(meeting.visible,first)
        XCTAssertEqual(meeting.changes,changes)
        XCTAssertTrue(meeting.holding)
        XCTAssertEqual(meeting.suppressed,1)
        XCTAssertNil(meeting.pending)
    }

    func testOneLateStartOverTwoActiveVoicesCountsOnce() {
        let now = Date()
        var meeting = Meeting()
        meeting.retention = 5
        meeting.ingest(Turn(.system,"First.",at:0,duration:5,speaker:"Call 1"),at:now)
        meeting.ingest(Turn(.system,"Second.",at:1,duration:4,speaker:"Call 2"),at:now)
        meeting.ingest(Turn(.microphone,"Third.",at:2,duration:2),at:now.addingTimeInterval(2))
        XCTAssertEqual(meeting.interruptions,2)
        meeting.tick(at:now.addingTimeInterval(6))
        XCTAssertEqual(meeting.interruptions,2)
        XCTAssertEqual(meeting.turns.map(\.interruption),[false])
    }
}
