import XCTest
@testable import CueCore

final class QuestionTests: XCTestCase {
    func testQuestionCommandsAndReplies() {
        for text in ["Walk me through the plan","What did you ship","And when?","Please tell us about yourself",
                     "Quick question, who owns this","Give us the latest","What?"] {
            XCTAssertTrue(Grounding.isQuestion(text),text)
        }
        for text in ["I asked what we shipped.","No.","Do not say it shipped.","Will do.",
                     "How we did it is documented.","Could be late.","What we shipped was a preview.","??"] {
            XCTAssertFalse(Grounding.isQuestion(text),text)
        }
    }
}
