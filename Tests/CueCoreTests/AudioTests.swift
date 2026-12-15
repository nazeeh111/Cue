import AVFoundation
import XCTest
@testable import CueCore

final class AudioTests: XCTestCase {
    func testConsentMatrix() {
        var c = Consent()
        XCTAssertThrowsError(try c.validate())
        c.confirmed = true
        XCTAssertNoThrow(try c.validate())
        c.engine = .deepgram
        XCTAssertFalse(c.confirmed)
        XCTAssertThrowsError(try c.validate())
        c.sendAudio = true
        XCTAssertThrowsError(try c.validate())
        c.confirmed = true
        XCTAssertNoThrow(try c.validate())
        c.limitMinutes = 0
        XCTAssertThrowsError(try c.validate())
        c.limitMinutes = 90
        c.mic = false
        c.system = false
        XCTAssertThrowsError(try c.validate())
    }
    func testSingleAppNeedsConsentAndCannotWidenToAllApps() {
        var c = Consent()
        c.confirmed = true
        c.restrictToApp = true
        XCTAssertFalse(c.confirmed)
        c.confirmed = true
        XCTAssertThrowsError(try c.validate()) { XCTAssertEqual($0 as? CueError,.application) }
        c.application = AudioTarget(id:1234567,bundleID:"example.synthetic",name:"Synthetic",launched:Date())
        XCTAssertFalse(c.confirmed)
        c.confirmed = true
        XCTAssertNoThrow(try c.validate())
        c.sendAudio = true
        c.confirmed = true
        c.restrictToApp = false
        XCTAssertFalse(c.confirmed || c.sendAudio)
        c.confirmed = true
        c.system = false
        XCTAssertFalse(c.confirmed)
    }
    func testSpeakerChangesAndOverlap() throws {
        let data = Data(#"""
        {"type":"Results","is_final":true,"start":1,"duration":3.5,"channel":{"alternatives":[{
          "transcript":"I wrote the tests. Was it shipped?",
          "words":[{"speaker":0,"word":"I","start":1,"end":1.1},
          {"speaker":0,"word":"wrote","start":1.1,"end":1.4},
          {"speaker":0,"word":"the","start":1.4,"end":1.6},
          {"speaker":0,"word":"tests","punctuated_word":"tests.","start":1.6,"end":2.6},
          {"speaker":1,"word":"Was","start":2.15,"end":2.8},
          {"speaker":1,"word":"it","start":2.8,"end":3},
          {"speaker":1,"word":"shipped","punctuated_word":"shipped?","start":3,"end":4.5}]}]}}
        """#.utf8)
        let turns = try DeepgramDecoder(.system).decode(data)
        XCTAssertEqual(turns.map(\.speaker),["Call 1","Call 2"])
        XCTAssertEqual(turns.map(\.text),["I wrote the tests.","Was it shipped?"])
        var meeting = Meeting()
        for turn in turns { meeting.ingest(turn) }
        XCTAssertEqual(meeting.interruptions,1)
        XCTAssertEqual(meeting.reply?.kind,.clarify)
        let me = try DeepgramDecoder(.microphone).decode(data)
        XCTAssertEqual(me.map(\.speaker),["You"])
    }
    func testRawPartialOutageAndExpiredQuota() throws {
        let d = DeepgramDecoder(.system)
        let interim = Data(#"{"type":"Results","is_final":false,"start":0.2,"duration":1,"channel":{"alternatives":[{"transcript":"Did we"}]}}"#.utf8)
        let guess = try XCTUnwrap(d.decode(interim).first)
        XCTAssertFalse(guess.final)
        var m = Meeting()
        m.ingest(guess)
        XCTAssertNil(m.reply)
        let quota = Data(#"{"type":"Error","err_code":"INSUFFICIENT_CREDITS","description":"expired quota"}"#.utf8)
        XCTAssertThrowsError(try d.decode(quota)) { XCTAssertEqual($0 as? CueError,.limit) }
        XCTAssertThrowsError(try d.decode(Data(#"{"type":"Error","description":"unavailable"}"#.utf8))) {
            XCTAssertEqual($0 as? CueError,.offline)
        }
        m.pause()
        XCTAssertTrue(m.partials.isEmpty)
    }
    func testResamplingAndDeviceChanges() throws {
        let converter = CueCore.AudioConverter(to:CueCore.AudioConverter.networkFormat)
        for hz in [48000.0,44100.0,16000.0,48000.0] {
            let format = try XCTUnwrap(AVAudioFormat(standardFormatWithSampleRate:hz,channels:1))
            let count = Int(hz/10)
            let input = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat:format,frameCapacity:AVAudioFrameCount(count)))
            input.frameLength = AVAudioFrameCount(count)
            for n in 0..<count { input.floatChannelData![0][n] = Float(sin(2*Double.pi*440*Double(n)/hz)*0.3) }
            var frames = 0
            var peak = 0
            for _ in 0..<10 {
                let converted = try converter.convert(input)
                XCTAssertEqual(converted.format.sampleRate,16000)
                XCTAssertEqual(converted.format.channelCount,1)
                frames += Int(converted.frameLength)
                let pcm = try XCTUnwrap(converted.int16ChannelData?[0])
                for n in 0..<Int(converted.frameLength) { peak = max(peak,abs(Int(pcm[n]))) }
            }
            frames += Int(try converter.drain()?.frameLength ?? 0)
            XCTAssertLessThanOrEqual(abs(frames - 16000), 32, "One second at \(hz) Hz produced \(frames) samples after drain")
            XCTAssertGreaterThan(peak,5000)
        }
    }
    @MainActor func testDeniedCaptureNeverStarts() async {
        let recorder = Capture()
        do {
            try await recorder.start(Consent()) { _ in XCTFail("No callback may run") }
            XCTFail("No capture before consent")
        } catch { XCTAssertEqual(error as? CueError,.consent) }
        XCTAssertFalse(recorder.running)
    }
}
