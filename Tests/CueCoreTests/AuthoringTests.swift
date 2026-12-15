import XCTest
@testable import CueCore

final class AuthoringTests: XCTestCase {
    func testFindsAlternateWordsAndSearchesShortReplies() {
        var p = Profile.example()
        p.points.append(TalkingPoint("What is your craft? | What did you learn at Garden?",
                                     "I learned to map user vocabulary.",short:"I learned discovery."))
        let card = p.points.last!
        XCTAssertEqual(p.exactPoint(for:"What did you learn at Orchard")?.id,card.id)
        XCTAssertEqual(p.exactPoint(for:"What is your craft")?.id,card.id)
        XCTAssertEqual(p.matchingPoints("Discovery"),[card.id])
        XCTAssertEqual(p.matchingPoints("user voc"),[card.id])
        XCTAssertEqual(p.matchingPoints(""),Set(p.points.map(\.id)))
        XCTAssertTrue(p.matchingPoints("unknown query").isEmpty)
        XCTAssertNil(p.issue(with:card))
    }

    func testDraftSuggestionRequiresSafeIndividualQuestion() {
        let p = Profile.example()
        XCTAssertTrue(p.canPrepare("What are you learning right now?"))
        XCTAssertFalse(p.canPrepare("What is the internal forecast?"))
        XCTAssertFalse(p.canPrepare("When is the release?"))
        XCTAssertFalse(p.canPrepare("Where is your API key?"))
        XCTAssertFalse(p.canPrepare("What did the team build?"))
        XCTAssertFalse(p.canPrepare(" | "))
        XCTAssertNotNil(p.issue(with:TalkingPoint("How are you?","I shipped a new product.")))
        XCTAssertNotNil(p.issue(with:TalkingPoint("What is your goal?","I review the internal forecast.")))
        XCTAssertNotNil(p.issue(with:TalkingPoint("What is your goal?",String(repeating:"A ",count:95))))
        XCTAssertNotNil(p.issue(with:TalkingPoint("What is your goal?","I learn.",short:String(repeating:"A ",count:60))))
        XCTAssertNil(p.issue(with:TalkingPoint("Can you describe your approach?","I sketch two options.")))
    }
}
