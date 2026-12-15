import XCTest
@testable import CueCore

final class InvariantTests: XCTestCase {
    func testRemoteFirstPersonQuestionCannotAttributeMyWorkToCaller() {
        var m = Meeting()
        m.ingest(Turn(.microphone,"I designed Atlas.",at:1))
        m.ingest(Turn(.system,"What was my contribution to Atlas?",at:4))
        XCTAssertEqual(m.reply?.kind,.clarify)
        m.hotkey()
        XCTAssertEqual(m.reply?.kind,.clarify)
        m.ask("What was my contribution to Atlas?",force:true)
        XCTAssertEqual(m.reply?.words,"I designed Atlas.")
    }

    func testDifferentActionIsNotShippingEvidence() {
        var m = Meeting()
        m.ingest(Turn(.system,"The team will check Atlas next week.",at:1))
        m.ask("Did the team ship Atlas?")
        XCTAssertEqual(m.reply?.kind,.clarify)
    }

    func testTopicAndOwnerAcrossIndependentOrders() {
        let start = Date()
        for name in ["Sam","Alex","Jo"] {
            for topic in ["Atlas","Ledger","Compass","Oak"] {
                for verb in ["designed","built","tested"] {
                    for reversed in [true,false] {
                        let me = "\(name) \(verb) \(topic)."
                        let them = "The team plans to ship \(topic) on Friday."
                        let lines = (reversed ? [me,them] : [them,me]).joined(separator:"\n")
                        var m = Meeting(name:name)
                        m.replace(Document(key:"project",origin:.obsidian,label:"Update.md",text:lines,date:start),at:start)
                        m.ingest(Turn(.system,"The team shipped an unrelated project.",at:1),at:start)
                        m.ingest(Turn(.system,"\(name) what was your contribution to \(topic) and what did the team ship",at:4),at:start)
                        XCTAssertEqual(m.reply?.words,"I \(verb) \(topic). \(them)")
                        XCTAssertEqual(m.reply?.evidence.map(\.quote),[me,them])
                        let before = m.generation
                        m.ingest(Turn(.system,"The team shipped \(topic) yesterday.",at:7),at:start)
                        XCTAssertEqual(m.reply?.kind,.clarify)
                        m.select("invalid",for:before,at:start)
                        XCTAssertEqual(m.reply?.kind,.clarify)
                        m.hide(true)
                        m.hotkey(at:start)
                        XCTAssertNil(m.visible)
                        m.erase()
                        XCTAssertTrue(m.documents.isEmpty && m.turns.isEmpty && m.reply == nil)
                    }
                }
            }
        }
    }
}

private final class SyntheticWire: URLProtocol, @unchecked Sendable {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        let mode = request.value(forHTTPHeaderField:"Fixture")
        let response = HTTPURLResponse(url:request.url!,statusCode:mode == "quota" ? 429 : 200,
            httpVersion:"HTTP/1.1",headerFields:["Content-Type":"text/event-stream"])!
        client?.urlProtocol(self,didReceive:response,cacheStoragePolicy:.notAllowed)
        let chunk = "data: {\"choices\":[{\"delta\":{\"content\":\"2\"}}]}\n\n"
        client?.urlProtocol(self,didLoad:Data(chunk.prefix(10).utf8))
        client?.urlProtocol(self,didLoad:Data(chunk.dropFirst(10).utf8))
        guard mode != "stall" else { return }
        if mode != "missing" { client?.urlProtocol(self,didLoad:Data("data: [DONE]\n\n".utf8)) }
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
    static func session(_ mode: String) -> URLSession {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [SyntheticWire.self]
        config.httpAdditionalHeaders = ["Fixture":mode]
        return URLSession(configuration:config)
    }
}

final class ProviderStreamTests: XCTestCase {
    let config = ProviderConfig(.ollama,model:"synthetic")
    func testCompleteTruncatedAndQuotaHTTPStreams() async throws {
        let selected = try await config.rank(.probe,transport:{ SyntheticWire.session("ok") })
        XCTAssertEqual(selected?.revision,"2")
        for (mode,errorCode) in [("quota",CueError.limit),("missing",.invalidResponse)] {
            do {
                _ = try await config.rank(.probe,transport:{ SyntheticWire.session(mode) })
                XCTFail("Invalid stream escaped validation")
            } catch { XCTAssertEqual(error as? CueError,errorCode) }
        }
    }
    func testCancelAfterFirstChunk() async throws {
        let first = expectation(description:"received a streaming token")
        let task = Task {
            try await config.rank(.probe,transport:{ SyntheticWire.session("stall") },onToken:{ first.fulfill() })
        }
        await fulfillment(of:[first],timeout:8)
        task.cancel()
        do { _ = try await task.value; XCTFail("Partial answer escaped cancellation") }
        catch {
            let cancelled = error is CancellationError || (error as? URLError)?.code == .cancelled
            XCTAssertTrue(cancelled,"Unexpected failure \(error)")
        }
    }
}
