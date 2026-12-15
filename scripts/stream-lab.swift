// Standalone local, synthetic-only diagnostic. Compile with the CueCore sources.
// The application bundle holds the only input. It never opens an audio device.
import AppKit
import AVFoundation

@main enum StreamTrial {
    @MainActor static func main() {
        let app = NSApplication.shared
        let delegate = StreamWindow()
        app.delegate = delegate
        app.setActivationPolicy(.regular)
        withExtendedLifetime(delegate) { app.run() }
    }
}

private struct Heard: Encodable {
    let lane: Int
    let start, end, elapsed, submitted: Double
    let text: String
    let partials: Int
    let first: Double?
}

private final class Ledger: @unchecked Sendable {
    let lock = NSLock()
    let file: FileHandle
    let start = ProcessInfo.processInfo.systemUptime
    var sent = 0.0
    var counts = [0,0]
    var first = [Double?](repeating:nil,count:2)
    var error: Error?
    init(_ url: URL) throws {
        try Data().write(to:url,options:.atomic)
        file = try FileHandle(forWritingTo:url)
    }
    var elapsed: Double { ProcessInfo.processInfo.systemUptime - start }
    func progress(_ seconds: Double) throws {
        try lock.withLock {
            if let error { throw error }
            sent = seconds
        }
    }
    func receive(_ value: Result<Turn,Error>) {
        lock.withLock {
            do {
                let turn = try value.get()
                let lane = turn.channel == .microphone ? 0 : 1
                if first[lane] == nil { first[lane] = elapsed }
                guard turn.final else { counts[lane] += 1; return }
                let row = Heard(lane:lane,start:turn.start,end:turn.end,elapsed:elapsed,submitted:sent,
                                text:turn.text,partials:counts[lane],first:first[lane])
                try file.write(contentsOf:JSONEncoder().encode(row)+Data([10]))
                first[lane] = nil
                counts[lane] = 0
            } catch { self.error = error }
        }
    }
}

private func streamSynthetic(_ input: URL, log: URL, progress: @escaping @Sendable (String) -> Void) async throws -> String {
    let file = try AVAudioFile(forReading:input,commonFormat:.pcmFormatFloat32,interleaved:false)
    guard file.processingFormat.channelCount == 2, file.processingFormat.sampleRate == 16000,
          file.length >= 16000*30, file.length <= 16000*60*120,
          let mono = AVAudioFormat(standardFormatWithSampleRate:16000,channels:1),
          let block = AVAudioPCMBuffer(pcmFormat:file.processingFormat,frameCapacity:1280) else { throw CueError.invalid }
    let state = try Ledger(log)
    defer { try? state.file.close() }
    let lanes = [Origin.microphone,Origin.system].map { origin in
        Lane(origin:origin,report:{ state.receive($0) })
    }
    defer { for lane in lanes { lane.stop() } }
    for lane in lanes { try Task.checkCancellation(); try await lane.startApple() }
    let warm = state.elapsed
    var next = warm
    var iteration = 0
    while file.framePosition < file.length {
        try Task.checkCancellation()
        try file.read(into:block,frameCount:1280)
        guard block.frameLength > 0, let samples = block.floatChannelData else { throw CueError.invalid }
        let seconds = Double(file.framePosition)/16000
        next += Double(block.frameLength)/16000
        let remaining = next - state.elapsed
        if remaining > 0 { try await Task.sleep(nanoseconds:UInt64(remaining*1_000_000_000)) }
        if remaining < -0.16 { next = state.elapsed }
        try state.progress(seconds)
        for (index,lane) in lanes.enumerated() {
            guard let pcm = AVAudioPCMBuffer(pcmFormat:mono,frameCapacity:block.frameLength),
                  let channel = pcm.floatChannelData?[0] else { throw CueError.invalid }
            pcm.frameLength = block.frameLength
            channel.update(from:samples[index],count:Int(block.frameLength))
            lane.submit(pcm)
        }
        if iteration % 100 == 0 { progress("Processed \(Int(seconds)) of \(file.length/16000) seconds on two channels") }
        iteration += 1
    }
    for lane in lanes { try await lane.finishTrial() }
    try state.progress(Double(file.length)/16000)
    try state.file.synchronize()
    return String(format:"Completed %.1f s in %.2f s including %.2f s startup",Double(file.length)/16000,state.elapsed,warm)
}

@MainActor private final class StreamWindow: NSObject, NSApplicationDelegate {
    var window: NSWindow!
    let status = NSTextField(wrappingLabelWithString:"Two generated voices. Uses Apple speech on this Mac. No microphone, system capture, playback or service.")
    let button = NSButton(title:"Run continuous comparison",target:nil,action:nil)
    var task: Task<Void,Never>?
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
    func applicationWillTerminate(_ notification: Notification) { task?.cancel() }
    func applicationDidFinishLaunching(_ notification: Notification) {
        window = NSWindow(contentRect:.init(x:0,y:0,width:510,height:210),styleMask:[.titled,.closable],backing:.buffered,defer:false)
        window.title = "Cue · Continuous speech test"
        window.isReleasedWhenClosed = false
        let title = NSTextField(labelWithString:"Synthetic call · Apple streaming")
        title.font = .systemFont(ofSize:19,weight:.medium)
        title.frame = .init(x:24,y:150,width:444,height:34)
        status.frame = .init(x:24,y:68,width:462,height:74)
        button.frame = .init(x:18,y:18,width:268,height:38)
        button.target = self
        button.action = #selector(run)
        [title,status,button].forEach { window.contentView?.addSubview($0) }
        window.center()
        window.makeKeyAndOrderFront(nil)
    }
    @objc func run() {
        if let task { task.cancel(); button.isEnabled = false; return }
        button.title = "Stop"
        status.stringValue = "Checking the installed English speech model…"
        let folder = Bundle.main.bundleURL.deletingLastPathComponent()
        let runID = UUID().uuidString
        task = Task { [self] in
            defer { button.title = "Run continuous comparison"; button.isEnabled = true; task = nil }
            let result: String
            do {
                guard let url = Bundle.main.url(forResource:"long-call",withExtension:"wav") else { throw CueError.invalid }
                result = try await streamSynthetic(url,log:folder.appendingPathComponent(runID+".jsonl")) { [weak self] line in
                    Task { @MainActor in if self?.task != nil { self?.status.stringValue = line } }
                }
            } catch is CancellationError { result = "Stopped" }
            catch { result = "Interrupted · "+CueError.message(error) }
            status.stringValue = result
            try? Data(result.utf8).write(to:folder.appendingPathComponent(runID+".txt"),options:.atomic)
        }
    }
}
