import XCTest
@testable import CueCore

final class ContextTests: XCTestCase {
    func testFollowUpRespectsTopicWindowAndClear() {
        let now = Date()
        var m = Meeting()
        m.ingest(Turn(.microphone,"I built the Orchard index.",at:1),at:now)
        m.ingest(Turn(.system,"The team plans to ship Orchard on Monday.",at:2),at:now)
        m.ingest(Turn(.system,"The team shipped Harbor on Friday.",at:3),at:now.addingTimeInterval(1))
        m.ask("What did you build for Orchard?",at:now.addingTimeInterval(2))
        XCTAssertEqual(m.visible?.words,"I built the Orchard index.")
        m.ask("Did it ship?",at:now.addingTimeInterval(7))
        XCTAssertEqual(m.visible?.words,"The team plans to ship Orchard on Monday.")
        XCTAssertEqual(m.visible?.question,"Did it ship?")
        m.ask("Is it live?",at:now.addingTimeInterval(60))
        XCTAssertEqual(m.visible?.kind,.clarify)
        m.dismiss(at:now.addingTimeInterval(61))
        m.ask("Did it ship?",at:now.addingTimeInterval(62),force:true)
        XCTAssertEqual(m.visible?.kind,.clarify)
    }

    func testHoldKeepsNewQuestionButLetsFactualCorrectionsThrough() {
        let now = Date()
        var m = Meeting()
        m.readingTime = 12
        Rehearsal.step(0,into:&m,at:now)
        Rehearsal.step(1,into:&m,at:now)
        m.ask("What did you build?",at:now.addingTimeInterval(5))
        XCTAssertNotNil(m.pending)
        Rehearsal.step(2,into:&m,at:now.addingTimeInterval(6))
        XCTAssertEqual(m.reply?.kind,.correction)
        m.tick(at:now.addingTimeInterval(13))
        XCTAssertEqual(m.reply?.words,Rehearsal.expected)
        m.tick(at:now.addingTimeInterval(19))
        XCTAssertEqual(m.reply?.words,Rehearsal.contribution)
        m.erase()
        m.apply(.example())
        XCTAssertEqual(m.readingTime,12)
    }

    func testReasonAndMethodRequireEvidence() {
        var m = Meeting()
        m.ingest(Turn(.microphone,"I designed the Orchard index.",at:1))
        m.ask("How did you design the Orchard index?")
        XCTAssertEqual(m.reply?.kind,.clarify)
        m.ask("Why did you design the Orchard index?",force:true)
        XCTAssertEqual(m.reply?.kind,.clarify)
    }

    func testExampleAnswersCanBeRehearsedAndUseAliases() throws {
        var p = try Profile.example().validated()
        XCTAssertEqual(p.preview("What did you design for Garden?")?.words,"I designed the Orchard index.")
        XCTAssertEqual(p.preview("When will the team ship Garden?")?.words,"The team plans to ship Orchard on Monday.")
        XCTAssertEqual(p.preview("How do you test a change?")?.words,p.points[0].response)
        p.length = .quick
        XCTAssertEqual(p.preview("What does your test process look like?")?.words,p.points[0].short)
        XCTAssertEqual(p.preview("What is the internal forecast?")?.words,"Could we take that separately?")
    }

    func testImportedPairsStartOffAndCannotBridgeSensitiveOrPrivateLines() throws {
        var p = Profile()
        p.excluded = "Hidden project"
        let example = """
        Q: Explain the pilot?
        A: My password is a fictional value.
        A: This must not get attached to the previous question.
        Q: Is it live?
        A: We shipped on Friday.
        [[private]]
        Q: Private question
        A: Private answer
        [[/private]]
        Q: Hidden project
        A: Withhold this.
        Q: How do you check results? | What does verification look like?
        A: I rerun the test from scratch.
        Short: I rerun it.
        """
        let pairs = try p.importAnswers(example)
        XCTAssertEqual(pairs.count,1)
        XCTAssertFalse(pairs[0].enabled)
        p.points = pairs
        XCTAssertEqual(p.preview("How do you check results?")?.kind,.clarify)
        p.points[0].enabled = true
        XCTAssertEqual(p.preview("How do you check results?")?.words,"I rerun the test from scratch.")
        p.length = .quick
        XCTAssertEqual(p.preview("What does verification look like?")?.words,"I rerun it.")
        XCTAssertThrowsError(try p.importAnswers(example))
    }
}
