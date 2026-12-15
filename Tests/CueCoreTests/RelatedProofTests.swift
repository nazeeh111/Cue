import XCTest
@testable import CueCore

final class RelatedProofTests: XCTestCase {
    func testRankerCannotSeeUnrelatedTurnsOrProfileAndScreen() throws {
        var m = Meeting()
        m.ingest(Turn(.microphone,"I built the Orchard index.",at:2))
        m.ingest(Turn(.microphone,"I designed the Harbor kiosk.",at:7))
        m.ask("What did I build for Orchard?")
        XCTAssertNil(m.rankingSelection())
        m.replace(Document(key:"snapshot",origin:.screen,label:"Screen",text:"Sam reviewed the Orchard index."))
        m.ingest(Turn(.microphone,"I reviewed the Orchard index.",at:11))
        let input = try XCTUnwrap(m.rankingSelection())
        XCTAssertEqual(input.evidence.count,2)
        XCTAssertTrue(input.evidence.allSatisfy { $0.origin == .microphone })
        XCTAssertFalse(input.prompt.contains("Harbor"))
        XCTAssertFalse(input.prompt.contains("Screen"))
        m.hold(true)
        XCTAssertNil(m.rankingSelection())
        m.hold(false)
        m.hide(true)
        XCTAssertNil(m.rankingSelection())
    }
    func testPrivateEvidenceCannotBeConstructedIntoAPrompt() {
        for origin: Origin in [.screen,.profile] {
            let privateLine = Citation(origin:origin,label:"Test",revision:"s",line:1,quote:"A private detail")
            XCTAssertThrowsError(try Selection(question:"What changed?",evidence:[privateLine]))
        }
    }
    func testAliasStaysWithinTheSession() {
        var p = Profile()
        p.aliases = "Internal nickname = Orchard"
        var m = Meeting()
        m.apply(p)
        m.ingest(Turn(.microphone,"I built Orchard.",at:1))
        m.ingest(Turn(.microphone,"I reviewed Orchard.",at:4))
        m.ask("What did you build for Internal nickname?")
        XCTAssertEqual(m.reply?.words,"I built Orchard.")
        XCTAssertNil(m.rankingSelection())
    }
}
