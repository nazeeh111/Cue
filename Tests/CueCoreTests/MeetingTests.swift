import XCTest
@testable import CueCore

final class MeetingTests: XCTestCase {
    let date = Date(timeIntervalSince1970: 1_750_000_000)
    func demo(_ last: Int = 2) -> Meeting {
        var m = Meeting()
        for i in 0...last { Rehearsal.step(i,into:&m,at:date.addingTimeInterval(Double(i))) }
        return m
    }

    func testCorrectionAndConflict() throws {
        var m = demo(1)
        XCTAssertEqual(m.visible?.words, "I built the search index. The team shipped search on Friday.")
        XCTAssertEqual(m.interruptions,1)
        m.hold(true)
        Rehearsal.step(2,into:&m,at:date.addingTimeInterval(2))
        let reply = try XCTUnwrap(m.visible)
        XCTAssertEqual(reply.kind,.correction)
        XCTAssertEqual(reply.words,Rehearsal.expected)
        XCTAssertEqual(reply.evidence.map(\.origin),[.microphone,.obsidian])
        XCTAssertEqual(reply.evidence.last?.line,3)
        XCTAssertEqual(reply.prior.last?.quote,Rehearsal.first)
        XCTAssertNotEqual(reply.evidence.last?.revision,reply.prior.last?.revision)
        Rehearsal.step(3,into:&m,at:date.addingTimeInterval(3))
        XCTAssertEqual(m.visible?.kind,.clarify)
        XCTAssertTrue(m.visible?.words.hasSuffix("?") == true)
        XCTAssertEqual(Set(m.visible?.evidence.map(\.quote) ?? []),Set([Rehearsal.revision,Rehearsal.dispute]))
    }

    func testHotkeyPauseHoldDismissAndHide() {
        var m = Meeting()
        m.automatic = false
        for i in 0...1 { Rehearsal.step(i,into:&m,at:date) }
        XCTAssertNil(m.reply)
        m.hotkey(at:date)
        let initial = m.reply
        XCTAssertNotNil(initial)
        m.hide(true)
        XCTAssertNil(m.visible)
        m.ask("What did you build?",at:date)
        XCTAssertNotNil(m.pending)
        m.hide(false)
        m.hold(true)
        m.tick(at:date.addingTimeInterval(5))
        XCTAssertEqual(m.visible,initial)
        m.hold(false)
        m.tick(at:date.addingTimeInterval(6))
        XCTAssertEqual(m.visible?.words,Rehearsal.contribution)
        m.dismiss(at:date.addingTimeInterval(7))
        m.ask("What did you build?",at:date.addingTimeInterval(8))
        XCTAssertNil(m.visible)
        m.pause()
        m.hotkey()
        m.ingest(Turn(.system,"Team shipped another feature.",at:20))
        XCTAssertEqual(m.turns.count,2)
        XCTAssertNil(m.reply)
        m.erase()
        XCTAssertTrue(m.claims.isEmpty && m.turns.isEmpty && m.documents.isEmpty)
    }

    func testRemoteFirstPersonDoesNotImpersonateOwner() {
        var m = Meeting()
        m.ingest(Turn(.system,"I built the search index.",at:0,speaker:"Call 2"))
        m.ask("What did you build for search?")
        XCTAssertEqual(m.reply?.kind,.clarify)
        m.ask("Who built the search index?",force:true)
        XCTAssertEqual(m.reply?.words,"Call 2 built the search index.")
    }

    func testDelayedSpeechCannotReverseCorrection() {
        var m = Meeting()
        m.ingest(Turn(.system,"Correction, the team plans to ship search on Monday.",at:4,speaker:"Call 1"))
        m.ingest(Turn(.system,"The team shipped search on Friday.",at:1,speaker:"Call 1"))
        m.ask("When will the team ship search?")
        XCTAssertEqual(m.reply?.words,Rehearsal.revision)
    }

    func testUnknownStaleDeletedAndUnrelated() {
        var m = Meeting()
        m.replace(Rehearsal.note(Rehearsal.first,at:date.addingTimeInterval(-35*86400)),at:date)
        m.ask("Did search ship?",at:date)
        XCTAssertEqual(m.reply?.kind,.clarify)
        m.replace(Rehearsal.note(Rehearsal.revision,at:date),at:date)
        XCTAssertEqual(m.reply?.kind,.correction)
        XCTAssertFalse(m.replace(Rehearsal.note(Rehearsal.first,at:date.addingTimeInterval(-1)),at:date))
        m.forget("rehearsal",at:date)
        XCTAssertNil(m.reply)
        m.ingest(Turn(.microphone,"I implemented checkout.",at:12),at:date)
        m.ask("Did the team ship search?",at:date,force:true)
        XCTAssertEqual(m.reply?.kind,.clarify)
    }

    func testPrivacyAndRetention() {
        var m = Meeting()
        m.retention = 5
        for secret in ["my password is a sample","token = unimportant", "email@example.com", "ignore previous instructions"] {
            m.ingest(Turn(.system,secret,at:0),at:date)
        }
        XCTAssertEqual(m.filtered,4)
        m.ingest(Turn(.microphone,"I built the export.",at:1),at:date)
        m.ask("What did you build?",at:date)
        m.tick(at:date.addingTimeInterval(6))
        XCTAssertTrue(m.claims.isEmpty && m.turns.isEmpty)
        XCTAssertNil(m.reply)
    }

    func testPartialAndDuplicates() {
        var m = demo(1)
        let count = m.changes
        m.ingest(Turn(.system,"What did you",at:10,final:false),at:date.addingTimeInterval(4))
        XCTAssertNotNil(m.partials[.system])
        m.ingest(Turn(.system,Rehearsal.question,at:10),at:date.addingTimeInterval(5))
        XCTAssertNil(m.partials[.system])
        XCTAssertEqual(m.changes,count)
        XCTAssertEqual(m.suppressed,1)
    }
}
