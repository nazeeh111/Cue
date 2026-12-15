import Foundation
import CueCore
import AVFoundation
import Speech

@main struct Check {
    enum Failure: String, Error { case badReplay, missingProof, mismatch, missingInput, stale, leak }
    static func main() async {
        do {
            let args = Array(CommandLine.arguments.dropFirst())
            switch args.first {
            case "--detect":
                guard args.count == 2 else { throw Failure.missingInput }
                try detection(URL(fileURLWithPath:args[1]))
            case "--continuous":
                guard args.count == 2 else { throw Failure.missingInput }
                try continuous(URL(fileURLWithPath:args[1]))
            case "--personal": try personal()
            case "--turns": try turnStudy()
            case "--soak": try soak(minutes:Int(args.dropFirst().first ?? "90") ?? 90)
            case "--decoded":
                guard args.count == 2 else { throw Failure.missingInput }
                try replay(file:URL(fileURLWithPath:args[1]))
            case "--native":
                guard args.count == 2 else { throw Failure.missingInput }
                try await native(URL(fileURLWithPath:args[1]))
            case "--github":
                guard args.count == 3 else { throw Failure.missingInput }
                try await github(args[1],args[2])
            case "--receiver": try await receive(Array(args.dropFirst()))
            case "--apple": print("Verified Apple Intelligence · \(try await ProviderConfig(.apple).verify()) s")
            case "--codex":
                guard args.count == 2 else { throw Failure.missingInput }
                let config = ProviderConfig(.codex,executable:URL(fileURLWithPath:args[1]))
                print("Verified Codex · \(try await config.verify()) s")
            case "--ollama":
                guard args.count == 2 else { throw Failure.missingInput }
                print("Verified Ollama · \(try await ProviderConfig(.ollama,model:args[1]).verify()) s")
            case nil, "--demo": try demo()
            default: throw Failure.missingInput
            }
        } catch {
            let code = (error as NSError).code
            let reason = (error as? Failure)?.rawValue ?? (error as? CueError)?.rawValue ?? "Could not complete check (\((error as NSError).domain) \(code))."
            FileHandle.standardError.write(Data("Check failed · \(reason)\n".utf8))
            exit(EXIT_FAILURE)
        }
    }
    static func printReply(_ reply: Reply?) {
        guard let r = reply else { print("No suggestion"); return }
        print("\(r.header)  \(r.words)")
        for c in r.evidence {
            let link = c.url?.scheme == "https" ? c.url!.absoluteString : ""
            print("  \(c.location)  \(c.quote) \(link)")
        }
        for c in r.prior where !r.evidence.contains(c) { print("  Before  \(c.location)  \(c.quote)") }
    }
    static func demo() throws {
        let date = Date()
        var m = Meeting()
        for index in 0...3 {
            Rehearsal.step(index,into:&m,at:date.addingTimeInterval(Double(index*5)))
            if index > 0 { printReply(m.visible) }
            switch index {
            case 1:
                guard m.reply?.words == Rehearsal.contribution + " " + Rehearsal.first else { throw Failure.badReplay }
            case 2:
                guard m.reply?.kind == .correction && m.reply?.words == Rehearsal.expected,
                      m.reply?.evidence.last?.line == 3 && m.reply?.evidence.last?.quote == Rehearsal.revision else { throw Failure.missingProof }
            case 3:
                guard m.reply?.kind == .clarify && m.reply?.evidence.count == 2 else { throw Failure.mismatch }
            default: break
            }
        }
    }
    static func github(_ first: String,_ second: String) async throws {
        guard first.count == 40,second.count == 40 else { throw Failure.missingInput }
        var m = Meeting()
        for (i,sha) in [first,second].enumerated() {
            let selection = try GitHubSource(repo:"nazeeh111/Cue",file:"Examples/Rollout.md",ref:sha)
            let context = ProcessInfo.processInfo.environment
            let token = context["GITHUB_ACTIONS"] == "true" ? context["CUE_CI_GITHUB_TOKEN"] : nil
            let doc = try await selection.load(token:token)
            guard doc.revision == sha, !doc.citations.isEmpty else { throw Failure.missingProof }
            if i == 0 { m.ingest(Turn(.microphone,Rehearsal.contribution,at:0),at:doc.date) }
            m.replace(doc.withIdentity("rollout"),at:doc.date)
            if i == 0 { m.ask(Rehearsal.question,at:doc.date) }
            printReply(m.reply)
        }
        guard m.reply?.kind == .correction, m.reply?.evidence.last?.revision == second,
              m.reply?.evidence.last?.line == 3, m.reply?.prior.last?.revision == first else { throw Failure.missingProof }
    }
    struct Decoded: Codable {
        let start, end: Double
        let lane: Int
        let text: String
        let ms: Double?
        let updates: Int?
    }
    static func replay(file: URL) throws {
        let list = try JSONDecoder().decode([Decoded].self,from:Data(contentsOf:file))
        guard list.count == 7 else { throw Failure.badReplay }
        let fm = FileManager.default
        let dir = fm.temporaryDirectory.appendingPathComponent("CueReplay-"+UUID().uuidString)
        try fm.createDirectory(at:dir,withIntermediateDirectories:true)
        defer { try? fm.removeItem(at:dir) }
        let note = dir.appendingPathComponent("Rollout.md")
        func change(_ text: String) throws -> CueCore.Document {
            try Data("# Search\n\n\(text)\n".utf8).write(to:note,options:.atomic)
            return try NoteReader.load(note)
        }
        var meeting = Meeting()
        let first = try change(Rehearsal.first)
        meeting.replace(first)
        let origin = Date()
        var afterCorrection: Reply?
        var original: Reply?
        var clash: Reply?
        var spokenFix: Reply?
        for (i,d) in list.enumerated() {
            guard d.start.isFinite,d.end.isFinite,d.start >= 0,d.end < 300,d.start < d.end else { throw Failure.badReplay }
            let time = origin.addingTimeInterval(d.end)
            let start = DispatchTime.now().uptimeNanoseconds
            // The synthetic fixture has exactly one known speaker on each isolated track.
            let turn = Turn(d.lane == 0 ? .microphone : .system,d.text,at:d.start,duration:d.end-d.start,
                            speaker:d.lane == 0 ? "You" : "Call 1")
            meeting.tick(at:time)
            meeting.ingest(turn,at:time)
            let cost = Double(DispatchTime.now().uptimeNanoseconds-start)/1e6
            print(String(format:"%02d  %.2f ms decision · %.1f ms decode · %d updates",i+1,cost,d.ms ?? 0,d.updates ?? 0))
            if i == 1 { original = meeting.reply; printReply(original) }
            if i == 2 {
                let newer = try change(Rehearsal.revision)
                guard meeting.replace(newer,at:time) else { throw Failure.stale }
                afterCorrection = meeting.reply
                printReply(afterCorrection)
            }
            if i == 3 { clash = meeting.reply; printReply(clash) }
            if i == 4 { spokenFix = meeting.reply; printReply(spokenFix) }
            if i == 6 { meeting.tick(at:time.addingTimeInterval(5)); printReply(meeting.reply) }
        }
        print("Overlaps \(meeting.interruptions) · visible changes \(meeting.changes)")
        let grounded = afterCorrection?.kind == .correction && afterCorrection?.evidence.last?.quote == Rehearsal.revision
            && afterCorrection?.prior.last?.revision == first.revision
        let personal = afterCorrection?.evidence.first?.origin == .microphone && afterCorrection?.words.lowercased() == Rehearsal.expected.lowercased()
        print("Initial \(original?.kind.rawValue ?? "missing") · revised \(grounded) · personal \(personal) · dispute \(clash?.kind == .clarify) · spoken correction \(spokenFix?.kind == .correction)")
        guard original?.words == Rehearsal.contribution + " " + Rehearsal.first, grounded, personal,
              clash?.kind == .clarify, clash?.evidence.count == 2,
              spokenFix?.kind == .correction, spokenFix?.words == Rehearsal.expected,
              meeting.reply?.words == "I designed the export panel.", meeting.interruptions == 3 else {
            throw Failure.badReplay
        }
    }

    static func native(_ folder: URL) async throws {
        guard await SpeechAssets.installed() else { throw CueError.speech }
        struct Timing: Decodable { let start,end:Double; let lane:Int }
        let timings = try JSONDecoder().decode([Timing].self,from:Data(contentsOf:folder.appendingPathComponent("reference.json")))
        guard timings.count == 7 else { throw Failure.badReplay }
        var records = [Decoded]()
        for (i,timing) in timings.enumerated() {
            let transcriber = SpeechTranscriber(locale:SpeechAssets.locale,preset:.progressiveTranscription)
            let analyzer = SpeechAnalyzer(modules:[transcriber])
            let file = try AVAudioFile(forReading:folder.appendingPathComponent("voice-\(i).wav"))
            let started = Date()
            let task = Task { () -> (String,Int) in
                var parts = [String](), count = 0
                for try await part in transcriber.results {
                    count += 1
                    if part.isFinal { parts.append(String(part.text.characters)) }
                }
                return (parts.joined(separator:" "),count)
            }
            try await analyzer.start(inputAudioFile:file,finishAfterFile:true)
            let (text,count) = try await task.value
            records.append(Decoded(start:timing.start,end:timing.end,lane:timing.lane,text:text,
                                   ms:Date().timeIntervalSince(started)*1000,updates:count))
        }
        let output = folder.appendingPathComponent("native-synthetic.json")
        try JSONEncoder().encode(records).write(to:output,options:.atomic)
        try replay(file:output)
    }

    static func receive(_ files: [String]) async throws {
        // Accept either a movie and an image or four independent received frames.
        guard files.count == 3 || files.count == 5 else { throw Failure.missingInput }
        let urls = files.map { URL(fileURLWithPath:$0) }
        let rows = try await Receiver.inspect(control:urls[0],received:Array(urls.dropFirst()))
        for (i,frame) in rows.enumerated() {
            print("Sample \(i) · slide \(frame.slide) · cue \(frame.cue) · dark fraction \(frame.darkFraction)")
        }
        guard rows.count == 5, rows.allSatisfy(\.passed) else { throw Failure.leak }
    }
}
