#if DEBUG
import AppKit
import CueCore
import Vision

/// This is a synthetic regression test. There is no event injection into a
/// user's meeting. Only the special debug fixture bundle can enter this path.
@MainActor enum AudioRehearsal {
    private struct Stamp: Decodable { let start,end:Double; let lane:Int }
    private struct Sample: Encodable {
        var name: String
        var input = "Apple speech audio"
        var finals = 0
        var partials = 0
        var overlaps = 0
        var draws = 0
        var questionToFinalMS: Double?
        var finalToFrameMS: Double?
        var questionToFrameMS: Double?
        var updateToFrameMS: Double?
        var quotedLine = 0
        var previousRevision = ""
        var nextRevision = ""
        var caughtConflict = false
        var recovered = false
        var visible = [Bool]()
        var lastQuestion = false
    }

    static func run(desk: Desk, folder: URL, draw: (String) throws -> UInt64) async throws {
        guard Bundle.main.bundleIdentifier == "io.github.nazeeh111.Cue.WindowLab",
              let stampFile = Bundle.main.url(forResource:"turns",withExtension:"json") else { return }
        // The disposable hosted runner may lack Apple's en-US asset. This
        // explicitly requested CI path does not install anything for Finder users.
        let replay = Bundle.main.url(forResource:"synthetic",withExtension:"json") != nil
        let environment = ProcessInfo.processInfo.environment
        if !replay, environment["GITHUB_ACTIONS"] == "true", environment["CUE_TEST_ENGLISH_ASSET"] == "1",
           !(await SpeechAssets.installed()) {
            do { try await SpeechAssets.install() }
            catch { throw CueError.speech }
        }
        let stamps = try JSONDecoder().decode([Stamp].self,from:Data(contentsOf:stampFile))
        guard stamps.count == 7, stamps[1].lane == 1, stamps[3].start - stamps[2].end > 0.5 else { throw CueError.invalid }
        let temp = FileManager.default.temporaryDirectory.appendingPathComponent("Cue-timing-"+UUID().uuidString)
        try FileManager.default.createDirectory(at:temp,withIntermediateDirectories:false,attributes:[.posixPermissions:0o700])
        defer { try? FileManager.default.removeItem(at:temp); desk.erase() }
        let note = temp.appendingPathComponent("Rollout.md")
        let revisionAt = (stamps[2].end+stamps[3].start)/2
        func apply(_ phrase: String) throws {
            try Data("# Search\n\n\(phrase)\n".utf8).write(to:note,options:.atomic)
            let doc = try NoteReader.load(note)
            guard desk.meeting.replace(doc) else { throw CueError.invalid }
        }

        for name in ["synthetic","noise"] {
            guard let source = Bundle.main.url(forResource:name,withExtension:replay ? "json" : "wav") else { throw CueError.invalid }
            desk.erase()
            desk.meeting = Meeting()
            desk.demoStep = 1
            try apply(Rehearsal.first)
            var item = Sample(name:name)
            if replay { item.input = "Timed final events" }
            var previousCount = 0
            var questionEnd: UInt64?, questionFinal: UInt64?, revision: UInt64?
            var files = [URL]()
            func ms(_ a: UInt64, _ b: UInt64) -> Double { (Double(b)-Double(a))/1e6 }
            func render() async throws {
                guard desk.meeting.changes > previousCount, let reply = desk.meeting.visible else { return }
                previousCount = desk.meeting.changes
                desk.updateWindows()
                let key = name+"-frame-"+String(item.draws+1)
                try await Task.sleep(for:.milliseconds(16))
                let appeared = try draw(key)
                files.append(folder.appendingPathComponent(key+".png"))
                item.draws += 1
                if reply.words == Rehearsal.contribution+" "+Rehearsal.first,
                   let end = questionEnd, let final = questionFinal, revision == nil {
                    item.questionToFinalMS = ms(end,final)
                    item.finalToFrameMS = ms(final,appeared)
                    item.questionToFrameMS = ms(end,appeared)
                }
                if reply.words == Rehearsal.expected && reply.kind == .correction, let changed = revision {
                    guard reply.emphasis == [Rehearsal.revision] else { throw CueError.invalidResponse }
                    if item.caughtConflict { item.recovered = true }
                    else if item.updateToFrameMS == nil {
                        item.updateToFrameMS = ms(changed,appeared)
                        item.quotedLine = reply.evidence.last?.line ?? 0
                        item.nextRevision = reply.evidence.last?.revision ?? ""
                        item.previousRevision = reply.prior.last?.revision ?? ""
                    }
                }
                if reply.kind == .clarify && reply.evidence.count == 2 { item.caughtConflict = true }
                if reply.words == "I designed the export panel." { item.lastQuestion = true }
            }
            let events = replay ? try FixtureStream.replay(source) : FixtureStream.play(source)
            for try await event in events {
                switch event {
                case .submitted(let seconds,let nanos):
                    if questionEnd == nil && seconds >= stamps[1].end { questionEnd = nanos }
                    if revision == nil && seconds >= revisionAt {
                        revision = DispatchTime.now().uptimeNanoseconds
                        desk.demoStep = 2
                        try apply(Rehearsal.revision)
                    }
                    desk.meeting.tick()
                case .transcript(var turn,let nanos):
                    if turn.final {
                        item.finals += 1
                        if turn.channel == .system && questionFinal == nil && Grounding.isQuestion(turn.text) {
                            questionFinal = nanos
                        }
                    } else { item.partials += 1 }
                    // The generated remote track has exactly one speaker.
                    if turn.channel == .system { turn.speaker = "Call 1" }
                    desk.meeting.ingest(turn)
                }
                try await render()
            }
            for _ in 0..<60 where desk.meeting.pending != nil {
                try await Task.sleep(for:.milliseconds(100))
                desk.meeting.tick()
                try await render()
            }
            item.overlaps = desk.meeting.interruptions
            desk.dismiss()
            for (index,url) in files.enumerated() {
                let text = try await readFrame(url)
                let words = [["index","friday"],["index","monday"],["confirm"],["index","monday"],["export","panel"]]
                let clutter = ["rollout","sources","00:11","00:13","44dd0b","8a95a6"].contains(where:text.contains)
                let retired = clutter || index > 0 && text.contains("friday")
                item.visible.append(!retired && index < words.count && words[index].allSatisfy { text.contains($0) })
            }
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted,.sortedKeys]
            try encoder.encode(item).write(to:folder.appendingPathComponent(name+"-timing.json"),options:.atomic)
        }
    }

    nonisolated private static func readFrame(_ url: URL) async throws -> String {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        try VNImageRequestHandler(url:url).perform([request])
        return (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator:" ").lowercased()
    }
}
#endif
