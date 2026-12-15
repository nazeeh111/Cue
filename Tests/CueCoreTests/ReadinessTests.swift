import XCTest
@testable import CueCore

final class ReadinessTests: XCTestCase {
    func testPersonalKnowledgeCanBeCheckedAsSpoken() throws {
        var p = Profile()
        p.name = "Sam"
        p.facts = """
        I use Swift and SQL.
        I studied statistics.
        I have 4 years of experience with mobile apps.
        I work on the Orchard pilot.
        The team plans to ship Orchard next week.
        Specify the owner.
        I designed the hidden project.
        """
        p.excluded = "hidden project"
        let sample = try p.validated()
        XCTAssertEqual(sample.preview("What tools do you use?")?.words,"I use Swift and SQL.")
        XCTAssertEqual(sample.preview("Tell me about your education.")?.words,"I studied statistics.")
        XCTAssertEqual(sample.preview("What is your experience with mobile apps?")?.words,"I have 4 years of experience with mobile apps.")
        XCTAssertEqual(sample.preview("What is your focus on Orchard?")?.words,"I work on the Orchard pilot.")
        XCTAssertEqual(sample.preview("Did you ship the Orchard pilot?")?.kind,.clarify)
        XCTAssertEqual(sample.reviewWork().count,6)
        XCTAssertEqual(sample.reviewWork()[4].claims.first?.reviewLabel,"Team · Plan")
        XCTAssertEqual(sample.reviewWork()[5].claims.count,0)
    }
    func testCannotImportAnotherPersonsExperienceAsYourOwn() {
        var m = Meeting()
        m.replace(Document(key:"note",origin:.obsidian,label:"Brief",text:"I studied economics."))
        m.ingest(Turn(.system,"I use Swift and SQL.",at:1))
        m.ask("What tools do you use?")
        XCTAssertEqual(m.reply?.kind,.clarify)
        m.ask("What is your education?",force:true)
        XCTAssertEqual(m.reply?.kind,.clarify)
    }
    func testPrivacyBoundaryAtClockChangeAndAppTermination() {
        XCTAssertNil(Capture.interruption(now:80,deadline:90,expectedOutput:12,currentOutput:12,selectedAppRunning:true))
        XCTAssertEqual(Capture.interruption(now:90,deadline:90,expectedOutput:12,currentOutput:12,selectedAppRunning:true),.budget)
        XCTAssertEqual(Capture.interruption(now:80,deadline:90,expectedOutput:12,currentOutput:nil,selectedAppRunning:true),.stopped)
        XCTAssertEqual(Capture.interruption(now:80,deadline:90,expectedOutput:12,currentOutput:13,selectedAppRunning:true),.stopped)
        XCTAssertEqual(Capture.interruption(now:80,deadline:90,expectedOutput:nil,currentOutput:nil,selectedAppRunning:false),.application)
        XCTAssertNil(Capture.interruption(now:80,deadline:90,expectedOutput:nil,currentOutput:nil,selectedAppRunning:nil))
    }
    func testReceiverDoesNotAcceptABlankImageOrUnreadablePanel() {
        XCTAssertFalse(Receiver.Frame(slide:false,cue:false,darkFraction:0,positive:false).passed)
        XCTAssertFalse(Receiver.Frame(slide:false,cue:false,darkFraction:1,positive:true).passed)
        XCTAssertFalse(Receiver.Frame(slide:true,cue:false,darkFraction:0.5,positive:false).passed)
        XCTAssertFalse(Receiver.Frame(slide:true,cue:true,darkFraction:0.0,positive:false).passed)
        XCTAssertTrue(Receiver.Frame(slide:false,cue:true,darkFraction:0.9,positive:true).passed)
        XCTAssertTrue(Receiver.Frame(slide:true,cue:false,darkFraction:0.01,positive:false).passed)
    }
}
