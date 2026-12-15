import XCTest
@testable import CueCore

final class RefreshTests: XCTestCase {
    func testRefreshTimingAndLimits() {
        XCTAssertEqual(RefreshSchedule.file.interval(publicCount:0),5)
        XCTAssertNil(RefreshSchedule.git(fixed:true,authenticated:true).interval(publicCount:0))
        XCTAssertNil(RefreshSchedule.git(fixed:true,authenticated:false).interval(publicCount:2))
        XCTAssertEqual(RefreshSchedule.git(fixed:false,authenticated:true).interval(publicCount:0),60)
        for count in 1...8 {
            let period = RefreshSchedule.git(fixed:false,authenticated:false).interval(publicCount:count)!
            XCTAssertLessThanOrEqual(count * (3600 / period),48)
        }
        XCTAssertTrue(RefreshSchedule.pauseAfter(CueError.limit))
        XCTAssertTrue(RefreshSchedule.pauseAfter(CueError.credentials))
        XCTAssertFalse(RefreshSchedule.pauseAfter(CueError.offline))
    }
    func testOnlyUnchangedMatchingRevisionSkipsFileDownload() async throws {
        let source = try GitHubSource(repo:"example/sample",file:"Rollout.md")
        let first = String(repeating:"c",count:40)
        let second = String(repeating:"d",count:40)
        var sha = first, calls = [String]()
        func get(_ request: URLRequest) async throws -> Data {
            XCTAssertEqual(request.httpMethod,"GET")
            let url = try XCTUnwrap(request.url)
            calls.append(url.path)
            if url.path.hasSuffix("/commits") {
                return Data("[{\"sha\":\"\(sha)\",\"commit\":{\"committer\":{\"date\":\"2026-01-01T00:00:00Z\"}}}]".utf8)
            }
            XCTAssertTrue(url.absoluteString.hasSuffix("?ref="+sha))
            let contents = Data((sha == first ? Rehearsal.first : Rehearsal.revision).utf8)
            return try JSONSerialization.data(withJSONObject:["type":"file","path":source.file,"size":contents.count,
                "encoding":"base64","content":contents.base64EncodedString()])
        }
        let original = try await source.load(fetch:get)
        XCTAssertEqual(calls.count,2)
        let checked = try await source.load(known:original,fetch:get)
        XCTAssertEqual(checked,original)
        XCTAssertEqual(calls.count,3)
        _ = try await source.load(known:original.withIdentity("unrelated"),fetch:get)
        XCTAssertEqual(calls.count,5)
        sha = second
        let revised = try await source.load(known:original,fetch:get)
        XCTAssertEqual(calls.count,7)
        XCTAssertEqual(revised.citations.first?.quote,Rehearsal.revision)
        XCTAssertEqual(revised.revision,second)
    }
}
