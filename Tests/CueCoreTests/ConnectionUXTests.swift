import XCTest
@testable import CueCore

final class ConnectionUXTests: XCTestCase {
    func testRepositoryAndPermalinkParsing() throws {
        let sha = String(repeating:"a",count:40)
        XCTAssertEqual(try RepositoryAddress("https://github.com/West/Orchard/").name,"West/Orchard")
        let commit = try RepositoryAddress("https://github.com/West/Orchard/commit/\(sha)")
        XCTAssertTrue(commit.commit)
        XCTAssertEqual(commit.revision,sha)
        let note = try RepositoryAddress("https://github.com/West/Orchard/blob/\(sha)/Ship%20log.md#L3")
        XCTAssertEqual(note.file,"Ship log.md")
        XCTAssertEqual(note.revision,sha)
        XCTAssertFalse(note.commit)
        for value in ["http://github.com/a/b","https://github.com.example/a/b","https://me@github.com/a/b",
                      "https://github.com/a/b?key=test","https://github.com/a/b/blob/main/Readme.md",
                      "a/b/commit/12","a/b/blob/\(sha)/private/example.md","a/b/blob/\(sha)/../example.md"] {
            XCTAssertThrowsError(try RepositoryAddress(value),value)
        }
    }
    func testPublicLookupIsScopedAndHasNoToken() async throws {
        let repos = try await Discovery.repositories(owner:"West") { req in
            XCTAssertEqual(req.httpMethod,"GET")
            XCTAssertEqual(req.url?.host,"api.github.com")
            XCTAssertEqual(req.url?.path,"/users/West/repos")
            XCTAssertNil(req.value(forHTTPHeaderField:"Authorization"))
            return Data(#"[{"full_name":"West/A","private":false},{"full_name":"East/B","private":false},{"full_name":"West/C","private":true},{"full_name":"West/A","private":false}]"#.utf8)
        }
        XCTAssertEqual(repos,["West/A"])
        do {
            _ = try await Discovery.repositories(owner:"West/other") { _ in XCTFail(); return Data() }
            XCTFail()
        } catch {}
    }
    func testOllamaListRejectsRemoteAndMalformedEntries() async throws {
        let names = try await Discovery.models { req in
            XCTAssertEqual(req.url?.absoluteString,"http://127.0.0.1:11434/api/tags")
            XCTAssertNil(req.value(forHTTPHeaderField:"Authorization"))
            return Data(#"{"models":[{"name":"example:1b"},{"name":"example:cloud"},{"name":"other","remote_model":"cloud"},{"name":"bad name"}]}"#.utf8)
        }
        XCTAssertEqual(names,["example:1b"])
    }
    func testChooseOnlyAfterReviewThenRecheckOnNewEvidence() throws {
        var m = Meeting()
        var p = Profile()
        p.points = [TalkingPoint("How do you approach uncertainty?", "I designed the Atlas dashboard.")]
        m.apply(p)
        m.ask("How do you tackle ambiguity?",force:true,remote:true)
        let plan = try XCTUnwrap(m.matchingPrompts())
        XCTAssertFalse(plan.input.prompt.contains("dashboard"))
        XCTAssertTrue(plan.input.prompt.contains("approach uncertainty"))
        XCTAssertThrowsError(try plan.input.accept("I invented an answer"))
        let selected = try XCTUnwrap(plan.input.accept("1"))
        let answer = try XCTUnwrap(m.matchedAnswer(plan,choice:selected))
        XCTAssertEqual(answer.words,"I designed the Atlas dashboard.")
        XCTAssertEqual(m.visible?.kind,.clarify)
        XCTAssertTrue(m.useMatch(plan,choice:selected))
        XCTAssertEqual(m.visible?.words,answer.words)
        XCTAssertFalse(m.useMatch(plan,choice:selected))
        m.ingest(Turn(.system,"Alex designed the Atlas dashboard.",at:1))
        XCTAssertEqual(m.visible?.kind,.clarify)
        XCTAssertEqual(m.visible?.evidence.count,2)
    }
    func testNoBlockedDisabledOrStalePromptAccess() throws {
        var m = Meeting()
        var p = Profile.example()
        p.points[0].enabled = false
        p.points.append(TalkingPoint("How is the internal forecast?", "Private"))
        p.points.append(TalkingPoint("When will we ship?", "Tomorrow"))
        m.apply(p)
        m.ask("How do you handle opposing ideas?",force:true)
        let plan = try XCTUnwrap(m.matchingPrompts())
        XCTAssertEqual(plan.input.evidence.count,1)
        let selected = try XCTUnwrap(plan.input.accept("1"))
        m.pause()
        XCTAssertNil(m.matchedAnswer(plan,choice:selected))
        m.resume()
        for q in ["Did the team ship?", "Tell me about yourself", "What is the internal forecast?", "Where is Garden?"] {
            m.ask(q,force:true)
            XCTAssertNil(m.matchingPrompts(),q)
        }
        m.apply(Profile())
        XCTAssertFalse(m.useMatch(plan,choice:selected))
    }
}
