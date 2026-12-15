import XCTest
@testable import CueCore

final class CorrectionTests: XCTestCase {
    func testNoisyVerbAsksUntilCorrected() throws {
        var m = Meeting()
        m.replace(Rehearsal.note(Rehearsal.revision,at:Date()))
        m.ask("Did the team ship search?")
        m.ingest(Turn(.system,"The team ships search yesterday.",at:9,id:"remote"))
        XCTAssertEqual(m.reply?.kind,.clarify)
        XCTAssertEqual(m.reply?.evidence.count,2)
        XCTAssertTrue(m.reply?.evidence.contains(where:{ $0.quote == "The team ships search yesterday." }) == true)
        try m.edit("remote",text:"The team shipped search yesterday.",channel:.system,speaker:"Call 1")
        XCTAssertEqual(m.reply?.kind,.clarify)
        XCTAssertTrue(m.reply?.evidence.contains(where: { $0.edited && $0.time == 9 }) == true)
        m.ingest(Turn(.system,"The team ships search yesterday.",at:9,id:"remote"))
        XCTAssertEqual(m.reply?.kind,.clarify)
        m.forgetTurn("remote")
        XCTAssertNil(m.visible)
        XCTAssertTrue(m.turns.isEmpty)
        m.ask("Did the team ship search?",force:true)
        XCTAssertEqual(m.reply?.words,Rehearsal.revision)
    }
    func testChangingSpeakerRechecksPersonalCredit() throws {
        var m = Meeting()
        m.ingest(Turn(.microphone,"I designed the index.",at:2,id:"a"))
        m.ask("What did you design?")
        XCTAssertEqual(m.reply?.kind,.answer)
        try m.edit("a",text:"I designed the index.",channel:.system,speaker:"Maya")
        XCTAssertEqual(m.reply?.kind,.clarify)
        XCTAssertTrue(m.reply?.prior.isEmpty == true)
        m.ask("Who designed the index?",force:true)
        XCTAssertEqual(m.reply?.words,"Maya designed the index.")
        XCTAssertThrowsError(try m.edit("a",text:"My password is sample",channel:.system,speaker:"Maya"))
        XCTAssertThrowsError(try m.edit("a",text:"I designed the index.",channel:.system,speaker:"You"))
    }
    func testEditsDoNotRenewExpiry() throws {
        let t = Date()
        var m = Meeting()
        m.retention = 10
        m.ingest(Turn(.microphone,"I wrote the index.",at:2,id:"a"),at:t)
        try m.edit("a",text:"I built the index.",channel:.microphone,speaker:"You",at:t.addingTimeInterval(8))
        m.tick(at:t.addingTimeInterval(11))
        XCTAssertTrue(m.turns.isEmpty && m.claims.isEmpty)
        XCTAssertThrowsError(try m.edit("a",text:"I built the index.",channel:.microphone,speaker:"You",at:t.addingTimeInterval(12)))
    }
}
