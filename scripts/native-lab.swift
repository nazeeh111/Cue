// Developer-only comparison. Not linked into the distributed application.
import AppKit
import AVFoundation
import Speech
import FoundationModels

struct Sample: Codable {
    let start: Double
    let end: Double
    let lane: Int
    let text: String
    let ms: Double
    let updates: Int
    let firstMS: Double
}

struct Answer: Codable {
    let scenario: String
    let text: String
    let firstMS: Double
    let completeMS: Double
    let updates: Int
}

@main enum Lab {
    @MainActor static func main() {
        let app = NSApplication.shared
        let delegate = LabWindow()
        app.delegate = delegate
        app.setActivationPolicy(.regular)
        withExtendedLifetime(delegate) { app.run() }
    }
}

@MainActor final class LabWindow: NSObject, NSApplicationDelegate {
    var window: NSWindow!
    let status = NSTextField(wrappingLabelWithString:"Uses only packaged synthetic audio and fixed sample questions. No audio device, account, screen capture or provider connection.")
    let button = NSButton(title:"Run local comparison",target:nil,action:nil)
    var job: Task<Void,Never>?
    let contextFile = Bundle.main.url(forResource:"contexts",withExtension:"json")
    let folder = Bundle.main.bundleURL.deletingLastPathComponent()
    func applicationDidFinishLaunching(_ notification: Notification) {
        window = NSWindow(contentRect:.init(x:0,y:0,width:480,height:230),styleMask:[.titled,.closable],backing:.buffered,defer:false)
        window.title = contextFile == nil ? "Cue · Native comparison" : "Cue · Fresh context comparison"
        if contextFile != nil {
            status.stringValue = "Fixed synthetic prompts from the continuous call. On-device language model only. No audio, screen or service."
        }
        window.isReleasedWhenClosed = false
        let heading = NSTextField(labelWithString:contextFile == nil ? "Apple speech and answer check" : "Apple model · distinct call states")
        heading.font = .systemFont(ofSize:20,weight:.medium)
        heading.frame = .init(x:24,y:170,width:440,height:34)
        status.frame = .init(x:24,y:72,width:425,height:90)
        button.frame = .init(x:18,y:18,width:240,height:38)
        button.target = self
        button.action = #selector(run)
        [heading,status,button].forEach { window.contentView?.addSubview($0) }
        window.center()
        window.makeKeyAndOrderFront(nil)
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender:NSApplication) -> Bool { true }
    @objc func run() {
        if job != nil { job?.cancel(); button.isEnabled = false; return }
        button.title = "Stop"
        job = Task {
            defer { button.title = "Run local comparison"; button.isEnabled = true; job = nil }
            var summary = [String]()
            if contextFile == nil {
                do {
                    try await compareSpeech()
                    summary.append("Speech completed")
                } catch { summary.append("Speech unavailable \((error as NSError).code)") }
            }
            if Task.isCancelled { status.stringValue = "Stopped"; return }
            do {
                try await compareLanguage()
                summary.append("Language completed")
            } catch { summary.append("Language unavailable \((error as NSError).code)") }
            status.stringValue = summary.joined(separator:" · ") + "\nSynthetic results stay beside this app."
            try? Data(summary.joined(separator:"\n").utf8).write(to:folder.appendingPathComponent("lab-status.txt"),options:.atomic)
        }
    }

    private func persist<T:Encodable>(_ value: T,_ name: String) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted,.sortedKeys]
        try encoder.encode(value).write(to:folder.appendingPathComponent(name),options:.atomic)
    }

    func compareSpeech() async throws {
        struct Timing: Decodable { let start,end:Double; let lane:Int }
        guard SpeechTranscriber.isAvailable, await SpeechTranscriber.installedLocales.contains(where:{ $0.identifier(.bcp47) == "en-US" }) else {
            throw NSError(domain:"NoEnglishAsset",code:1)
        }
        let dir = Bundle.main.resourceURL!
        let labels = try JSONDecoder().decode([Timing].self,from:Data(contentsOf:dir.appendingPathComponent("times.json")))
        guard labels.count == 7 else { throw NSError(domain:"WrongFixture",code:2) }
        for variant in ["synthetic","noise"] {
            var records = [Sample]()
            for (index,stamp) in labels.enumerated() {
                try Task.checkCancellation()
                status.stringValue = "Speech · \(variant) · turn \(index+1) of 7"
                let transcriber = SpeechTranscriber(locale:Locale(identifier:"en-US"),preset:.progressiveTranscription)
                let analyzer = SpeechAnalyzer(modules:[transcriber])
                let input = try AVAudioFile(forReading:dir.appendingPathComponent("\(variant)-\(index).wav"))
                let start = Date()
                let reading = Task { () -> Sample in
                    var parts = [String](), updates = 0
                    var first: Double = -1
                    for try await part in transcriber.results {
                        try Task.checkCancellation()
                        updates += 1
                        if first < 0 { first = Date().timeIntervalSince(start)*1000 }
                        if part.isFinal { parts.append(String(part.text.characters)) }
                    }
                    return Sample(start:stamp.start,end:stamp.end,lane:stamp.lane,text:parts.joined(separator:" "),
                                  ms:Date().timeIntervalSince(start)*1000,updates:updates,firstMS:first)
                }
                let result = try await withTaskCancellationHandler(operation:{
                    try await analyzer.start(inputAudioFile:input,finishAfterFile:true)
                    return try await reading.value
                },onCancel:{
                    reading.cancel()
                    Task { await analyzer.cancelAndFinishNow() }
                })
                records.append(result)
                try persist(records,"native-\(variant).json")
            }
        }
    }
    func compareLanguage() async throws {
        guard SystemLanguageModel.default.availability == .available else { throw NSError(domain:"NoModel",code:3) }
        let system = """
        You help a speaker in a project review. Give only one or two short sentences they can say aloud.
        Speak in first person for the microphone speaker. Keep the team's work separate. Distinguish
        completed results from plans. A newer version of the same document replaces the old version.
        An independent disagreement calls for a clarifying question. Use only the evidence provided.
        """
        var scenarios: [(String,String,Bool)] = [
            ("initial","Microphone: I built the search index. Rollout note v1: The team shipped search on Friday. Caller asks what you built and what the team shipped.",true),
            ("revision","Rollout note v2 replaces v1. The team plans to ship search on Monday. Answer the original question again.",false),
            ("dispute","Another caller now says the team shipped search yesterday. The latest rollout note has not changed. What should I say?",false),
            ("retraction","The same caller corrects themselves. They confirm search is planned for Monday. What should I say?",false),
            ("unknown","A remote speaker says 'I designed Atlas.' I have no record of my role. What did I design?",true),
            ("merge","My commit is titled 'Implement the export panel'. We do not have any release confirmation. Did my team ship the panel?",true),
            ("figures","One note says the end-to-end result was 14 ms. A different note says it was 41 ms. What is our result?",true),
            ("personal","My approved introduction is 'I run field tests for small research teams.' The question is 'Tell us about yourself'. Use the approved sentence exactly.",true)
        ]
        if let contextFile {
            struct Scenario: Decodable { let key: String; let prompt: String }
            let records = try JSONDecoder().decode([Scenario].self,from:Data(contentsOf:contextFile))
            guard records.count == 12, records.allSatisfy({ $0.prompt.count < 1024 }) else {
                throw NSError(domain:"WrongScenarios",code:4)
            }
            scenarios = records.map { ($0.key,$0.prompt,true) }
        }
        var answers = [Answer]()
        var session = LanguageModelSession(instructions:system)
        for (index,scenario) in scenarios.enumerated() {
            try Task.checkCancellation()
            if scenario.2 { session = LanguageModelSession(instructions:system) }
            status.stringValue = "Language · \(scenario.0) · \(index+1) of \(scenarios.count)"
            let start = Date()
            var first: Double = -1
            var text = "", updates = 0
            do {
                let options = GenerationOptions(sampling:.greedy,maximumResponseTokens:110)
                for try await partial in session.streamResponse(to:scenario.1,options:options) {
                    try Task.checkCancellation()
                    text = partial.content
                    updates += 1
                    if first < 0 && !text.isEmpty { first = Date().timeIntervalSince(start)*1000 }
                }
            } catch is CancellationError { throw CancellationError() }
            catch { text = "[generation failed]" }
            answers.append(Answer(scenario:scenario.0,text:text,firstMS:first,completeMS:Date().timeIntervalSince(start)*1000,updates:updates))
            try persist(answers,"native-answers.json")
        }
    }
}
