import XCTest
import CryptoKit
@testable import CueCore

final class ProfileTests: XCTestCase {
    func fixture() -> Profile {
        var p = Profile()
        p.workspace = "Example project"
        p.name = "Sam"
        p.role = "Search engineer"
        p.introduction = "I work on retrieval. I care about reproducibility."
        p.focus = "I'm testing offline search."
        p.facts = "I designed the Atlas index.\nThe team plans to ship Atlas on Friday."
        p.aliases = "Compass = Atlas"
        p.excluded = "Quartz, never name"
        p.points = [TalkingPoint("How do you debug? | How do you diagnose an incident?",
                                 "I start with the smallest reproducible case. I save the input.",short:"I reproduce it first.")]
        return p
    }
    func testPreviewSpokenAndShortVersions() throws {
        var p = try fixture().validated()
        XCTAssertEqual(p.preview("Can you tell me about yourself?")?.words,p.introduction)
        XCTAssertEqual(p.preview("What is your role?")?.words,"My role is Search engineer.")
        XCTAssertEqual(p.preview("What are you working on?")?.words,p.focus)
        XCTAssertEqual(p.preview("How do you debug?")?.words,p.points[0].response)
        XCTAssertEqual(p.preview("How do you diagnose an incident?")?.evidence.first?.origin,.profile)
        p.length = .quick
        XCTAssertEqual(p.preview("How do you debug?")?.words,p.points[0].short)
        XCTAssertEqual(p.preview("Introduce yourself.")?.words,"I work on retrieval.")
        p.points[0].enabled = false
        XCTAssertEqual(p.preview("How do you debug?")?.kind,.clarify)
    }

    func testDifferentPersonalitiesAreIsolated() {
        var a = fixture(), b = fixture()
        a.workspace = "Red"
        b.workspace = "Blue"
        b.introduction = "I work in operations."
        var session = Meeting()
        session.apply(a)
        session.ask("Introduce yourself")
        XCTAssertEqual(session.reply?.words,a.introduction)
        session.ingest(Turn(.microphone,"I designed a red project.",at:1))
        session.replace(Rehearsal.note("The team shipped Red.",at:Date()))
        session.apply(b)
        XCTAssertTrue(session.documents.isEmpty && session.turns.isEmpty && session.reply == nil)
        session.ask("Introduce yourself")
        XCTAssertEqual(session.reply?.words,b.introduction)
        XCTAssertEqual(session.reply?.evidence.first?.label,"Blue · Introduction")
        session.apply(nil)
        session.ask("Introduce yourself")
        XCTAssertEqual(session.reply?.kind,.clarify)
        XCTAssertTrue(session.claims.isEmpty)
    }

    func testOwnershipAliasesAndConflictBeatCannedAnswer() throws {
        var p = try fixture().validated()
        p.points.append(TalkingPoint("Did the team ship Atlas?", "I shipped Atlas."))
        var m = Meeting()
        m.apply(p)
        m.ask("What did you design for Compass and what did the team ship?")
        XCTAssertEqual(m.reply?.words,"I designed the Atlas index. The team plans to ship Atlas on Friday.")
        p.order = .team
        m.apply(p)
        m.ask("What did you design for Compass and what did the team ship?")
        XCTAssertEqual(m.reply?.words,"The team plans to ship Atlas on Friday. I designed the Atlas index.")
        m.ingest(Turn(.system,"The team shipped Atlas.",at:1))
        m.ask("Did the team ship Atlas?",force:true)
        XCTAssertEqual(m.reply?.kind,.clarify)
        XCTAssertEqual(m.reply?.evidence.count,2)
        XCTAssertFalse(m.reply?.words.contains("I shipped") == true)
    }

    func testBlockedContentDoesNotSurviveFiltering() {
        var p = fixture()
        p.facts += "\nI built Quartz."
        p.points.append(TalkingPoint("Tell me your secret project","I built Quartz."))
        var m = Meeting()
        m.apply(p)
        m.ingest(Turn(.microphone,"I built QUARTZ.",at:1))
        m.ingest(Turn(.system,"Did we ship quartz?",at:3,final:false))
        m.replace(Rehearsal.note("The team shipped Quártz.",at:Date()))
        m.ask("Did we ship QUARTZ?")
        XCTAssertEqual(m.reply?.words,"Could we take that separately?")
        XCTAssertFalse(m.question?.lowercased().contains("quartz") == true)
        XCTAssertTrue(m.turns.isEmpty && m.partials.isEmpty)
        XCTAssertTrue(m.documents.values.flatMap(\.citations).isEmpty)
        XCTAssertFalse(m.claims.contains(where:{ $0.spoken.contains("Quartz") }))
        XCTAssertEqual(p.preview("Tell me your secret project")?.words.contains("Quartz"),nil)
    }

    func testEncryptedProfilesRoundTripAndTamperDetection() throws {
        var library = ProfileBook()
        let profile = fixture()
        try library.put(profile)
        let key = SymmetricKey(size:.bits256)
        var sealed = try library.seal(with:key)
        XCTAssertNil(sealed.range(of:Data(profile.introduction.utf8)))
        XCTAssertNotEqual(try library.seal(with:key),sealed)
        XCTAssertEqual(try ProfileBook.open(sealed,with:key),library)
        XCTAssertThrowsError(try ProfileBook.open(sealed,with:SymmetricKey(size:.bits256)))
        sealed[sealed.startIndex] ^= 1
        XCTAssertThrowsError(try ProfileBook.open(sealed,with:key))
        library.remove(profile.id)
        XCTAssertTrue(library.profiles.isEmpty && library.selected == nil)
    }

    func testBadFieldsAndDuplicateTriggers() {
        var p = fixture()
        p.facts = "My password is test only"
        XCTAssertThrowsError(try p.validated())
        p = fixture()
        p.aliases = "bad alias"
        XCTAssertThrowsError(try p.validated())
        p = fixture()
        p.points.append(TalkingPoint("How do you debug?", "I pair with someone."))
        XCTAssertEqual(p.preview("How do you debug?")?.kind,.clarify)
    }
}
