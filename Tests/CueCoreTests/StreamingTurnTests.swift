import XCTest
@testable import CueCore

final class StreamingTurnTests: XCTestCase {
    private func fragment(_ text: String, start: Double, final: Bool = true, boundary: Bool = false,
                          tag: Int? = nil) throws -> Data {
        var best: [String:Any] = ["transcript":text]
        if let tag { best["words"] = [["speaker":tag,"word":text,"start":start,"end":start+0.5]] }
        return try JSONSerialization.data(withJSONObject:[
            "type":"Results", "start":start, "duration":0.5, "is_final":final,
            "speech_final":boundary, "channel":["alternatives":[best]]
        ])
    }
    func testPartialThenTwoFinalSegmentsProduceOneFullQuestion() throws {
        var decoder = StreamingTurns(.system)
        var m = Meeting()
        m.ingest(Turn(.microphone,Rehearsal.contribution,at:0))
        m.replace(Rehearsal.note(Rehearsal.first,at:Date()))
        let cut = try fragment("What did you build for search",start:2,tag:0)
        for item in try decoder.decode(cut) { m.ingest(item) }
        XCTAssertNil(m.visible)
        XCTAssertNotNil(m.partials[.system])
        let more = try fragment("and what",start:2.55,final:false)
        for item in try decoder.decode(more) { m.ingest(item) }
        XCTAssertNil(m.visible)
        let final = try fragment("and what did the team ship?",start:2.6,boundary:true,tag:0)
        let complete = try decoder.decode(final)
        XCTAssertEqual(complete.count,1)
        XCTAssertEqual(complete[0].text,Rehearsal.question)
        for turn in complete { m.ingest(turn) }
        XCTAssertEqual(m.visible?.words,Rehearsal.contribution+" "+Rehearsal.first)
        XCTAssertEqual(m.changes,1)
    }
    func testDifferentSpeakerEndsPreviousWithoutCombiningVoices() throws {
        var decoder = StreamingTurns(.system)
        _ = try decoder.decode(fragment("We shipped Atlas.",start:1,tag:0))
        let pair = try decoder.decode(fragment("Did it ship?",start:1.2,boundary:true,tag:1))
        XCTAssertEqual(pair.map(\.speaker),["Call 1","Call 2"])
        var m = Meeting()
        for turn in pair { m.ingest(turn) }
        XCTAssertEqual(m.interruptions,1)
        XCTAssertEqual(m.reply?.words,"The team shipped Atlas.")
    }
    func testUtteranceEndDoesNotCommitStaleOrWithheldContent() throws {
        var decoder = StreamingTurns(.system)
        let sentence = try fragment("Where is the pilot?",start:1)
        _ = try decoder.decode(sentence)
        _ = try decoder.decode(sentence)
        XCTAssertTrue(try decoder.decode(Data(#"{"type":"UtteranceEnd","last_word_end":-1}"#.utf8)).isEmpty)
        let end = Data(#"{"type":"UtteranceEnd","last_word_end":1.5}"#.utf8)
        XCTAssertEqual(try decoder.decode(end).first?.text,"Where is the pilot?")
        XCTAssertTrue(try decoder.decode(end).isEmpty)
        let filtered = try decoder.decode(fragment("That password is",start:3))
        XCTAssertTrue(filtered.allSatisfy({ !$0.final && $0.text.isEmpty }))
        XCTAssertTrue(try decoder.decode(fragment("unavailable",start:3.6,boundary:true)).isEmpty)
        XCTAssertEqual(try decoder.decode(fragment("All clear.",start:4.5,boundary:true)).count,1)
    }
    func testDiarizationOnlyForRemoteMix() {
        let mic = StreamingTurns.endpoint(for:.microphone).absoluteString
        let call = StreamingTurns.endpoint(for:.system).absoluteString
        XCTAssertTrue(mic.contains("mip_opt_out=true") && call.contains("mip_opt_out=true"))
        XCTAssertFalse(mic.contains("diarize"))
        XCTAssertTrue(call.contains("diarize_model=v1"))
        XCTAssertTrue(call.hasPrefix("wss://api.deepgram.com/"))
        XCTAssertFalse(call.contains("diarize=true"))
    }
}
