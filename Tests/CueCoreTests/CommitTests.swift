import XCTest
@testable import CueCore

final class CommitTests: XCTestCase {
    private func load(_ handle: String) async throws -> Document {
        let feed = try CommitFeed(repo:"demo/example",login:handle)
        let time = ISO8601DateFormatter().string(from:Date())
        let metadata: [[String:Any]] = [
            ["sha":String(repeating:"c",count:40),"author":["login":"Sam"],
             "commit":["message":"Fix Atlas parser\n\nDetails omitted","committer":["date":time]]],
            ["sha":String(repeating:"d",count:40),"author":["login":"Teammate"],
             "commit":["message":"Release the export","committer":["date":time]]],
            ["sha":String(repeating:"b",count:40),"author":["login":"Sam"],
             "commit":["message":"token = example","committer":["date":time]]]
        ]
        return try await feed.load { request in
            XCTAssertEqual(request.url?.absoluteString,"https://api.github.com/repos/demo/example/commits?per_page=12")
            XCTAssertEqual(request.httpMethod,"GET")
            return try JSONSerialization.data(withJSONObject:metadata)
        }
    }

    func testCommitCanCreditOnlyMatchedLoginAndCannotProveShipping() async throws {
        let doc = try await load("sam")
        XCTAssertEqual(doc.citations.count,2)
        XCTAssertEqual(doc.citations[0].author,.personal)
        XCTAssertEqual(doc.citations[1].author,.unknown)
        XCTAssertEqual(doc.citations[0].quote,"Fix Atlas parser")
        var meeting = Meeting(name:"Sam")
        meeting.replace(doc)
        meeting.ask("Which commit did I author for Atlas?")
        XCTAssertEqual(meeting.reply?.kind,.answer)
        XCTAssertEqual(meeting.reply?.words,"I authored the change “Fix Atlas parser”.")
        XCTAssertEqual(meeting.reply?.evidence.first?.url?.lastPathComponent,String(repeating:"c",count:40))
        meeting.ask("Did Atlas ship?",force:true)
        XCTAssertEqual(meeting.reply?.kind,.clarify)
        meeting.ask("Did the team release the export?",force:true)
        XCTAssertEqual(meeting.reply?.kind,.clarify)
        let unmatched = try await load("different")
        var second = Meeting()
        second.replace(unmatched)
        second.ask("What did I commit for Atlas?")
        XCTAssertEqual(second.reply?.kind,.clarify)
    }

    func testCannotCreditAnUnlinkedCommit() async throws {
        let doc = try await load("")
        XCTAssertTrue(doc.citations.allSatisfy { $0.author == .unknown })
        var m = Meeting()
        m.replace(doc)
        XCTAssertTrue(m.claims.isEmpty)
    }
    func testCatchUpAskBackAndNextStep() {
        var m = Meeting()
        m.perform(.catchUp)
        XCTAssertEqual(m.reply?.kind,.clarify)
        m.ingest(Turn(.system,"The team plans to ship Atlas next week.",at:1))
        m.perform(.nextStep)
        XCTAssertEqual(m.visible?.words,"The team plans to ship Atlas next week.")
        m.perform(.followUp)
        XCTAssertEqual(m.visible?.kind,.clarify)
        XCTAssertTrue(m.visible?.words.hasSuffix("?") == true)
        m.hide(true)
        m.perform(.catchUp)
        XCTAssertNil(m.visible)
        m.hide(false)
        m.pause()
        m.perform(.catchUp)
        XCTAssertNil(m.visible)
    }
}
