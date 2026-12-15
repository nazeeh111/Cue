import XCTest
import AVFoundation
@testable import CueCore

/// Exercises URLSession and the production message readers on real loopback
/// sockets. No external endpoint, microphone, model or user account is involved.
final class ConnectionTests: XCTestCase {
    private final class Server {
        let job = Process()
        let input = Pipe()
        let port: UInt16
        init() throws {
            let tool = URL(fileURLWithPath:#filePath).deletingLastPathComponent().deletingLastPathComponent()
                .deletingLastPathComponent().appendingPathComponent("scripts/test-stream.py")
            job.executableURL = URL(fileURLWithPath:"/usr/bin/env")
            job.arguments = ["python3","-I",tool.path]
            let output = Pipe()
            job.standardOutput = output
            job.standardInput = input
            try job.run()
            let line = String(decoding:output.fileHandleForReading.availableData,as:UTF8.self)
            let status = line.trimmingCharacters(in:.whitespacesAndNewlines)
            if status == "loopback-bind-denied" {
                let environment = ProcessInfo.processInfo.environment
                if environment["GITHUB_ACTIONS"] == "true" || environment["CUE_REQUIRE_LOOPBACK"] == "1" {
                    throw CueError.permission
                }
                throw XCTSkip("Local socket binding was denied. Use the required hosted macOS connection tests.")
            }
            port = try XCTUnwrap(UInt16(status))
        }
        func stop() {
            try? input.fileHandleForWriting.close()
            if job.isRunning { job.waitUntilExit() }
        }
        func request(_ scenario: String) throws -> URLRequest {
            var request = try ProviderConfig(.ollama,model:scenario).chatRequest(.probe,key:nil)
            request.url = URL(string:"http://127.0.0.1:\(port)/v1/chat/completions")
            return request
        }
    }

    func testEventStreamOnLoopback() async throws {
        let server = try Server()
        defer { server.stop() }
        let start = ProcessInfo.processInfo.systemUptime
        let value = try await ProviderConfig.readStream(server.request("valid"),session:Transport.ephemeral())
        XCTAssertEqual(try Selection.probe.accept(value)?.revision,"2")
        print("Loopback · complete response in \(Int(1000*(ProcessInfo.processInfo.systemUptime-start))) ms")
        for (scenario,expected) in [("401",CueError.credentials),("402",.limit),("429",.limit),("503",.offline),
                                    ("504",.timeout),("partial",.invalidResponse),("invalid",.invalidResponse)] {
            do {
                let raw = try await ProviderConfig.readStream(server.request(scenario),session:Transport.ephemeral())
                _ = try Selection.probe.accept(raw)
                XCTFail("Unexpected result in \(scenario)")
            } catch { XCTAssertEqual(error as? CueError,expected,scenario) }
        }
    }

    func testCancelWhileWaitingForEndOfStream() async throws {
        let server = try Server()
        defer { server.stop() }
        let received = expectation(description:"First response bytes")
        let request = try server.request("cancel")
        let task = Task {
            try await ProviderConfig.readStream(request,session:Transport.ephemeral()) { received.fulfill() }
        }
        await fulfillment(of:[received],timeout:12)
        let start = ProcessInfo.processInfo.systemUptime
        task.cancel()
        do {
            _ = try await task.value
            XCTFail("Incomplete output escaped cancellation")
        } catch {
            XCTAssertTrue(error is CancellationError || (error as? URLError)?.code == .cancelled)
        }
        let elapsed = ProcessInfo.processInfo.systemUptime-start
        print("Loopback · cancelled in \(Int(elapsed*1000)) ms")
        XCTAssertLessThan(elapsed,7,"Cancellation waited for the server's eight-second stall")
    }

    func testSpeechSocketHandlesSpeakerSwitchAndQuota() async throws {
        let server = try Server()
        defer { server.stop() }
        let events = AsyncStream<Result<Turn,Error>>.makeStream()
        let lane = Lane(origin:.system) { event in events.continuation.yield(event) }
        defer { lane.stop(); events.continuation.finish() }
        let timeout = Task {
            try await Task.sleep(for:.seconds(15))
            events.continuation.finish()
        }
        defer { timeout.cancel() }
        let url = try XCTUnwrap(URL(string:"ws://127.0.0.1:\(server.port)/speech"))
        let buffer = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat:CueCore.AudioConverter.networkFormat,frameCapacity:1600))
        buffer.frameLength = 1600
        let samples = try XCTUnwrap(buffer.int16ChannelData?[0])
        for i in 0..<1600 { samples[i] = i % 2 == 0 ? 7 : -7 }
        let start = ProcessInfo.processInfo.systemUptime
        lane.startSocket(URLRequest(url:url))
        lane.submit(buffer)
        var meeting = Meeting()
        meeting.ingest(Turn(.microphone,Rehearsal.contribution,at:0))
        meeting.replace(Rehearsal.note(Rehearsal.first,at:Date()))
        var speakers = [String](), partials = 0, limited = false
        for await result in events.stream {
            switch result {
            case .success(let turn):
                meeting.ingest(turn)
                if !turn.final {
                    partials += 1
                    XCTAssertNil(meeting.visible)
                } else {
                    speakers.append(turn.speaker)
                    if speakers.count == 1 {
                        let lag = ProcessInfo.processInfo.systemUptime-start
                        print("Loopback · complete question in \(Int(lag*1000)) ms")
                        XCTAssertEqual(meeting.visible?.words,Rehearsal.contribution+" "+Rehearsal.first)
                        meeting.replace(Rehearsal.note(Rehearsal.revision,at:Date()))
                        XCTAssertEqual(meeting.visible?.kind,.correction)
                    }
                }
            case .failure(let error):
                limited = (error as? CueError) == .limit
                events.continuation.finish()
            }
        }
        XCTAssertEqual(partials,2)
        XCTAssertEqual(speakers,["Call 1","Call 2"])
        XCTAssertEqual(meeting.visible?.kind,.clarify)
        XCTAssertTrue(limited)
    }
}
