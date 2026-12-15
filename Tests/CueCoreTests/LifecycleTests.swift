import XCTest
@testable import CueCore

final class LifecycleTests: XCTestCase {
    func testExpiryInvalidatesEvenUncitedRanking() {
        let origin = Date()
        var m = Meeting()
        m.retention = 6
        m.ingest(Turn(.microphone,"I built Atlas.",at:0),at:origin)
        m.ingest(Turn(.microphone,"I designed Boreal.",at:4),at:origin.addingTimeInterval(4))
        m.ask("What did you design for Boreal?",at:origin.addingTimeInterval(4))
        let version = m.generation
        XCTAssertEqual(m.reply?.words,"I designed Boreal.")
        m.tick(at:origin.addingTimeInterval(7))
        XCTAssertNotEqual(m.generation,version)
        XCTAssertEqual(m.turns.count,1)
        XCTAssertEqual(m.claims.count,1)
        XCTAssertEqual(m.reply?.words,"I designed Boreal.")
    }

    func testSnapshotDoesNotRenewOldProof() {
        let origin = Date()
        var m = Meeting()
        func snapshot(_ phrase: String,_ when: Double) {
            let d = origin.addingTimeInterval(when)
            m.replace(Document(key:"window",origin:.screen,label:"Window",text:phrase,date:d),at:d)
        }
        snapshot("The team shipped Atlas.",0)
        m.ask("Did the team ship Atlas?",at:origin.addingTimeInterval(55))
        XCTAssertEqual(m.reply?.kind,.answer)
        snapshot("The team plans to ship Atlas.",59)
        m.tick(at:origin.addingTimeInterval(61))
        XCTAssertEqual(m.reply?.kind,.correction)
        XCTAssertTrue(m.reply?.prior.isEmpty == true)
        m.tick(at:origin.addingTimeInterval(120))
        XCTAssertNil(m.reply)
        XCTAssertTrue(m.documents.isEmpty)
    }

    func testProviderHTTPBoundary() throws {
        let url = try XCTUnwrap(URL(string:"https://api.github.com/repos/owner/project/commits"))
        var r = URLRequest(url:url)
        XCTAssertTrue(Transport.canUsePublicReader(r,.cannotFindHost))
        XCTAssertFalse(Transport.canUsePublicReader(r,.timedOut))
        XCTAssertFalse(Transport.canUsePublicReader(r,.serverCertificateUntrusted))
        r.setValue("test",forHTTPHeaderField:"Authorization")
        XCTAssertFalse(Transport.canUsePublicReader(r,.cannotFindHost))
        r.setValue(nil,forHTTPHeaderField:"Authorization")
        r.httpMethod = "POST"
        XCTAssertFalse(Transport.canUsePublicReader(r,.cannotFindHost))
        r = URLRequest(url:URL(string:"https://example.invalid/repos/o/r/commits")!)
        XCTAssertFalse(Transport.canUsePublicReader(r,.cannotFindHost))
    }

    func testRevisedFinalWithdrawsQuestion() {
        var m = Meeting()
        m.ingest(Turn(.system,"Did Atlas ship?",at:1,id:"a"))
        XCTAssertNotNil(m.reply)
        m.ingest(Turn(.system,"Atlas is still blocked.",at:1,id:"a"))
        XCTAssertNil(m.reply)
        XCTAssertNil(m.question)
    }
    func testCLIProviderWithSyntheticProcess() async throws {
        let fm = FileManager.default
        let temp = fm.temporaryDirectory.appendingPathComponent("CueTests-\(UUID().uuidString)")
        try fm.createDirectory(at:temp,withIntermediateDirectories:true)
        defer { try? fm.removeItem(at:temp) }
        let url = temp.appendingPathComponent("codex")
        func command(_ body: String) throws {
            let stub = """
            #!/bin/sh
            if [ "$1" = login ]; then echo "Logged in using ChatGPT"; exit 0; fi
            [ "$1" = exec ] && [ "$2" = --json ] && [ "$3" = --ephemeral ] || exit 1
            [ "$4" = --ignore-user-config ] && [ "$7" = read-only ] || exit 1
            cat > /dev/null
            \(body)
            """
            try Data(stub.utf8).write(to:url,options:.atomic)
            try fm.setAttributes([.posixPermissions:0o700],ofItemAtPath:url.path)
        }
        try command(#"""
        echo '{"type":"item.completed","item":{"type":"agent_message","text":"2"}}'
        echo '{"type":"turn.completed"}'
        """#)
        let provider = ProviderConfig(.codex,executable:url)
        let latency = try await provider.verify()
        XCTAssertGreaterThan(latency,0)
        try command("exec /bin/sleep 15")
        let task = Task { try await provider.verify() }
        try await Task.sleep(for:.milliseconds(350))
        let start = Date()
        task.cancel()
        do { _ = try await task.value; XCTFail("cancelled result escaped") }
        catch is CancellationError {}
        XCTAssertLessThan(Date().timeIntervalSince(start),8)
    }
}
