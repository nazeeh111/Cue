import XCTest
@testable import CueCore

final class CreditTests: XCTestCase {
    func testPreparedAnswerCannotOverruleAnotherOwner() {
        var p = Profile()
        p.name = "Robin"
        p.points = [TalkingPoint("What did you build?", "I built Maple.",short:"I built Cedar.")]
        for short in [false,true] {
            p.length = short ? .quick : .natural
            let chosen = short ? "Cedar" : "Maple"
            let claim = "Jules built \(chosen)."
            var meeting = Meeting()
            meeting.apply(p)
            meeting.ingest(Turn(.system,claim,at:1))
            meeting.ask("What did you build?",force:true)
            XCTAssertEqual(meeting.reply?.kind,.clarify)
            XCTAssertEqual(meeting.reply?.evidence.map(\.quote),["I built \(chosen).",claim])
        }
    }

    func testDenialAgainstSpecificWorkDoesNotEraseOtherWork() {
        var m = Meeting(name:"Alex")
        m.ingest(Turn(.microphone,"I built the Quartz importer.",at:1))
        m.ingest(Turn(.microphone,"I tested the Quartz importer.",at:4))
        m.ingest(Turn(.system,"Alex didn't build the Quartz importer.",at:7))
        m.ask("Who built the Quartz importer?",force:true)
        XCTAssertEqual(m.reply?.kind,.clarify)
        XCTAssertEqual(m.reply?.evidence.count,2)
        m.ask("Who tested the Quartz importer?",force:true)
        XCTAssertEqual(m.reply?.words,"I tested the Quartz importer.")
    }

    func testRemoteFirstPersonDenialsDoNotTransfer() {
        var m = Meeting()
        m.ingest(Turn(.microphone,"I designed Mica.",at:1))
        m.ingest(Turn(.system,"I never designed Mica.",at:5,speaker:"Call 2"))
        m.ingest(Turn(.system,"I did not build Mica.",at:7,speaker:"Call 2"))
        m.ask("What did you design for Mica?",force:true)
        XCTAssertEqual(m.visible?.words,"I designed Mica.")
        m.ask("Who built Mica?",force:true)
        XCTAssertEqual(m.reply?.kind,.clarify)
    }

    func testSpecificCorrectionCannotDeleteAnotherAction() {
        var m = Meeting()
        m.ingest(Turn(.microphone,"I tested the Maple dashboard.",at:1))
        m.ingest(Turn(.microphone,"I designed the Maple dashboard.",at:3))
        m.ingest(Turn(.microphone,"Correction, I did not design the Maple dashboard.",at:6))
        m.ask("Who designed the Maple dashboard?",force:true)
        XCTAssertEqual(m.visible?.kind,.clarify)
        m.ask("Who tested the Maple dashboard?",force:true)
        XCTAssertEqual(m.visible?.words,"I tested the Maple dashboard.")
        m.ingest(Turn(.microphone,"Correction, I designed the Maple dashboard.",at:9))
        m.ask("Who designed the Maple dashboard?",force:true)
        XCTAssertEqual(m.visible?.words,"I designed the Maple dashboard.")
    }

    func testIndependentDenialAndPreparedClaimChangeLive() {
        var p = Profile()
        p.name = "Jay"
        p.points = [TalkingPoint("Who wrote Stream?", "I wrote Stream.")]
        var m = Meeting()
        m.apply(p)
        m.ask("Who wrote Stream?",force:true)
        XCTAssertEqual(m.reply?.kind,.answer)
        m.ingest(Turn(.system,"Jay has not written Stream.",at:1))
        XCTAssertEqual(m.reply?.kind,.clarify)
        XCTAssertEqual(m.reply?.evidence.map(\.origin),[.profile,.system])
        XCTAssertNil(m.rankingSelection())
        m.forgetTurn(m.turns[0].id)
        XCTAssertNil(m.visible)
    }
}
