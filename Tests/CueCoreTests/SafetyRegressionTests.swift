import XCTest
@testable import CueCore

final class SafetyRegressionTests: XCTestCase {
    func testImplausibleTensePromptsQuestionWithoutChangingTranscript() {
        for line in ["The team ships Atlas yesterday.", "The team launched Atlas tomorrow.",
                     "We release Atlas last week.", "The team will ship Atlas yesterday."] {
            var m = Meeting()
            m.ingest(Turn(.system,line,at:1,speaker:"Customer"))
            m.ask("Did the team ship Atlas?")
            XCTAssertEqual(m.reply?.kind,.clarify,line)
            XCTAssertEqual(m.reply?.evidence.first?.quote,line,line)
            XCTAssertEqual(m.turns.first?.text,line)
            m.perform(.catchUp)
            XCTAssertEqual(m.reply?.kind,.clarify,line)
        }
    }

    func testInflectedTopicCanWarnWithoutBecomingEvidenceOfSuccess() {
        for pair in [("search","searched"),("archive","archived"),("index","indexed")] {
            var m = Meeting()
            m.replace(Rehearsal.note("The team plans to ship \(pair.0) on Monday.",at:Date()))
            m.ask("Did the team ship \(pair.0)?")
            let line = "The team ships \(pair.1) yesterday."
            m.ingest(Turn(.system,line,at:7,speaker:"Guest 1"))
            XCTAssertEqual(m.reply?.kind,.clarify)
            XCTAssertTrue(m.reply?.evidence.contains(where:{ $0.quote == line }) == true)
            m.ingest(Turn(.system,"Correction, the team plans to ship \(pair.0) on Monday.",at:11,speaker:"Guest 1"))
            XCTAssertEqual(m.reply?.kind,.correction)
            XCTAssertEqual(m.reply?.words,"The team plans to ship \(pair.0) on Monday.")
            m.ask("Did the team ship \(pair.1)?",force:true)
            XCTAssertEqual(m.reply?.kind,.clarify)
        }
    }
    func testFutureTenseAndEnvironmentsAreNotProofOfDeployment() {
        var upcoming = Meeting()
        upcoming.ingest(Turn(.system,"The team ships Atlas tomorrow.",at:1))
        upcoming.ask("What's the ETA for Atlas?")
        XCTAssertEqual(upcoming.reply?.words,"The team ships Atlas tomorrow.")
        XCTAssertEqual(upcoming.claims.first?.stage,.plan)
        for line in ["We deployed Atlas to staging.", "The team deployed Atlas in a sandbox.",
                     "We released Atlas and then rolled it back.", "We might have shipped Atlas."] {
            var m = Meeting()
            m.ingest(Turn(.system,line,at:1))
            m.ask("Is Atlas live in production?")
            XCTAssertEqual(m.reply?.kind,.clarify,line)
        }
    }

    func testUnidentifiedCallersCannotRetractEachOthersStatements() {
        var m = Meeting()
        m.ingest(Turn(.system,Rehearsal.first,at:1,id:"first"))
        m.ingest(Turn(.system,"Correction, "+Rehearsal.revision,at:8,id:"second"))
        m.ask("What did the team ship for search?")
        XCTAssertEqual(m.reply?.kind,.clarify)
        XCTAssertEqual(m.reply?.evidence.count,2)
    }

    func testExplicitDenialOverridesNoIndependentSource() {
        for line in ["We never shipped Atlas.", "The team hasn’t shipped Atlas.",
                     "The team didn’t release Atlas.", "The team did not launch Atlas."] {
            var m = Meeting()
            m.replace(Rehearsal.note("The team shipped Atlas.",at:Date()))
            m.ingest(Turn(.system,line,at:1))
            m.ask("Did Atlas ship?")
            XCTAssertEqual(m.reply?.kind,.clarify,line)
            XCTAssertEqual(m.reply?.evidence.count,2,line)
        }
    }

    func testErasureAndWithheldFinalWinOverLateMessages() {
        for redact in [true,false] {
            var m = Meeting()
            let t = Turn(.microphone,"I built Atlas.",at:1,id:"a")
            m.ingest(t)
            m.ask("What did you build?")
            XCTAssertEqual(m.reply?.kind,.answer)
            if redact {
                m.ingest(Turn(.microphone,"I built Atlas. My password is private.",at:1,id:"a"))
                XCTAssertEqual(m.filtered,1)
            } else {
                m.forgetTurn("a")
            }
            m.ingest(t)
            XCTAssertTrue(m.turns.isEmpty)
            XCTAssertTrue(m.claims.isEmpty)
            XCTAssertNil(m.reply)
            m.ask("What did you build?",force:true)
            XCTAssertEqual(m.reply?.kind,.clarify)
        }
    }

    func testTwoRemoteSpeakersCanOverlapAtTheSameStart() {
        let response = Data(#"""
        {"type":"Results","is_final":true,"start":1,"duration":1.5,"channel":{"alternatives":[{"transcript":"yes no",
          "words":[{"speaker":0,"word":"yes","start":1,"end":2.2},{"speaker":1,"word":"no","start":1,"end":2.5}]}]}}
        """#.utf8)
        var m = Meeting()
        do {
            for row in try DeepgramDecoder(.system).decode(response) { m.ingest(row) }
        } catch { XCTFail("A well-formed response should decode") }
        XCTAssertEqual(Set(m.turns.map(\.speaker)),["Call 1","Call 2"])
        XCTAssertEqual(m.interruptions,1)
        XCTAssertEqual(m.turns.filter(\.interruption).count,1)
    }

    func testIndependentFiguresAndAlternativeOwnersAreNeverGuessed() {
        for pair in [
            ("The end-to-end result was 14 ms.","The end-to-end result was 41 ms.","What was the end-to-end result?"),
            ("Sam designed the console.","Mia designed the console.","Who designed the console?"),
            ("The decision is red.","The decision is blue.","What is the decision?")
        ] {
            var m = Meeting()
            for (n,q) in [pair.0,pair.1].enumerated() {
                m.replace(Document(key:"d\(n)",origin:.obsidian,label:"D\(n)",text:q))
            }
            m.ask(pair.2)
            XCTAssertEqual(m.reply?.kind,.clarify,pair.2)
            XCTAssertEqual(m.reply?.evidence.count,2,pair.2)
        }
    }

    func testOnlyTheActualTaskCanAnswerWhatsDone() {
        var m = Meeting()
        m.ingest(Turn(.microphone,"I built the search index.",at:1))
        m.ingest(Turn(.system,"What did you build for search?",at:2))
        XCTAssertEqual(m.reply?.words,"I built the search index.")
        m.ingest(Turn(.system,"We never shipped search.",at:4))
        m.ask("Is search live?",force:true)
        XCTAssertEqual(m.reply?.words,"The team never shipped search.")
    }
}
