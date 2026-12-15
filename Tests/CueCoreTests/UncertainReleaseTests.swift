import XCTest
@testable import CueCore

final class UncertainReleaseTests: XCTestCase {
    func testMissingEndingsCanRaiseAWarningButCannotClaimARelease() {
        for verb in ["ship","release","deploy","launch"] {
            let quote = "The team \(verb) Quartz yesterday."
            var m = Meeting()
            m.ingest(Turn(.system,quote,at:1,speaker:"Call 1"))
            m.ask("Did the team ship Quartz?",force:true)
            XCTAssertEqual(m.visible?.kind,.clarify)
            XCTAssertEqual(m.visible?.evidence.first?.quote,quote)
            let plan = "The team plans to ship Quartz on Thursday."
            m.replace(Document(key:"sample",origin:.obsidian,label:"Note",text:plan))
            XCTAssertEqual(m.visible?.kind,.clarify)
            XCTAssertEqual(m.visible?.evidence.count,2)
            m.ingest(Turn(.system,"Correction, the team plans to ship Quartz on Thursday.",at:5,speaker:"Call 1"))
            XCTAssertEqual(m.visible?.words,plan)
        }
    }

    func testAgreementWithoutATenseMarkerRequiresClarification() {
        var m = Meeting()
        m.ingest(Turn(.system,"Our team release Quartz on Thursday.",at:1))
        m.ask("When will the team release Quartz?",force:true)
        XCTAssertEqual(m.visible?.kind,.clarify)
        XCTAssertEqual(m.claims.first?.stage,.uncertain)
    }
}
