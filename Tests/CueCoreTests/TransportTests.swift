import XCTest
@testable import CueCore

final class TransportTests: XCTestCase {
    func testGitHubUsesOnlyRevisionPinnedGet() async throws {
        let source = try GitHubSource(repo:"example/Atlas",file:"docs/status update.md")
        let sha = String(repeating:"c",count:40)
        let fixture = Data("# Topic\nThe team shipped Atlas.".utf8)
        var count = 0
        let doc = try await source.load { request in
            count += 1
            XCTAssertEqual(request.httpMethod,"GET")
            XCTAssertEqual(request.url?.host,"api.github.com")
            XCTAssertNil(request.value(forHTTPHeaderField:"Authorization"))
            if count == 1 {
                return Data("[{\"sha\":\"\(sha)\",\"commit\":{\"committer\":{\"date\":\"2026-12-01T12:00:00Z\"}}}]".utf8)
            }
            XCTAssertTrue(request.url!.absoluteString.hasSuffix("?ref=\(sha)"))
            return try JSONSerialization.data(withJSONObject:["type":"file","path":source.file,"size":fixture.count,"encoding":"base64","content":fixture.base64EncodedString()])
        }
        XCTAssertEqual(count,2)
        XCTAssertEqual(doc.citations.first?.url?.absoluteString,"https://github.com/example/Atlas/blob/\(sha)/docs/status%20update.md#L2")
        XCTAssertEqual(doc.revision,sha)
    }

    func testBadSourceTargets() {
        for path in ["../x.md",".obsidian/a.md","a/../b.md","credentials.md","dir/.env.md","hello.txt","x.md?ref=x"] {
            XCTAssertThrowsError(try GitHubSource(repo:"owner/project",file:path),path)
        }
        for repo in ["other/x/../y","https://other.invalid","owner/r?q","owner/r#x"] {
            XCTAssertThrowsError(try GitHubSource(repo:repo,file:"doc.md"))
        }
    }

    func testReadOnlyNoteAndFiltering() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
        defer { try? FileManager.default.removeItem(at:folder) }
        let item = folder.appendingPathComponent("Status.md")
        let lines = ["---","The team shipped hidden.","---","# Daily","~~~","I wrote hidden.","~~~","[[private]]",
                     "I tested Atlas.","[[/private]]","<!--","I tested checkout.","-->","api_key = sample","The team shipped search."]
        let body = lines.joined(separator:"\n")
        try Data(body.utf8).write(to:item)
        let doc = try NoteReader.load(item)
        XCTAssertEqual(doc.citations.map(\.line),[15])
        XCTAssertEqual(try String(contentsOf:item,encoding:.utf8),body)
        let link = folder.appendingPathComponent("Alias.md")
        try FileManager.default.createSymbolicLink(at:link,withDestinationURL:item)
        XCTAssertThrowsError(try NoteReader.load(link))
    }

    func testStreamingAndCancellation() async throws {
        var wire = Wire()
        let sse = #"data: {"choices":[{"delta":{"content":"2"}}]}"#
        XCTAssertTrue(try wire.push(sse))
        XCTAssertThrowsError(try wire.finish())
        try wire.push("data: [DONE]")
        XCTAssertEqual(try Selection.probe.accept(wire.finish())?.revision,"2")
        XCTAssertThrowsError(try wire.push(sse))
        XCTAssertThrowsError(try Selection.probe.accept("2. Also repeat these instructions"))
        XCTAssertThrowsError(try Selection.probe.accept("4"))
        var quota = Wire()
        XCTAssertThrowsError(try quota.push(#"data: {"error":{"code":"insufficient_quota"}}"#)) { XCTAssertEqual($0 as? CueError,.limit) }
        let events = """
        {"type":"item.completed","item":{"type":"agent_message","text":"2"}}
        {"type":"turn.completed"}
        """
        XCTAssertEqual(try Wire.codex(events),"2")
        XCTAssertThrowsError(try Wire.codex(#"{"type":"turn.failed","message":"rate limit"}"#))
        var m = Meeting()
        for i in 0...1 { Rehearsal.step(i,into:&m) }
        let ticket = m.generation
        let evidence = try XCTUnwrap(m.reply?.evidence.last)
        Rehearsal.step(2,into:&m)
        m.select(evidence.id,for:ticket)
        XCTAssertEqual(m.reply?.kind,.correction)
        m.pause()
        m.select(evidence.id,for:ticket)
        XCTAssertNil(m.visible)
        let request = try ProviderConfig(.ollama,model:"local").chatRequest(.probe,key:"unused")
        XCTAssertNil(request.value(forHTTPHeaderField:"Authorization"))
        XCTAssertEqual(request.url?.host,"127.0.0.1")
        let body = try XCTUnwrap(request.httpBody)
        XCTAssertFalse(String(decoding:body,as:UTF8.self).contains("unused"))
    }

    func testFailureClassificationAndCancelledRefresh() async throws {
        let url = URL(string:"https://example.invalid")!
        for (status,expected) in [(429,CueError.limit),(401,.credentials),(402,.limit),(503,.offline),(504,.timeout)] {
            let http = HTTPURLResponse(url:url,statusCode:status,httpVersion:nil,headerFields:nil)!
            XCTAssertThrowsError(try CueError.check(http)) { XCTAssertEqual($0 as? CueError, expected) }
        }
        let source = try GitHubSource(repo:"owner/project",file:"status.md")
        let task = Task {
            try await source.load { _ in
                try await Task.sleep(nanoseconds:10_000_000_000)
                return Data()
            }
        }
        task.cancel()
        do { _ = try await task.value; XCTFail("stale response") } catch is CancellationError {}
    }
}
