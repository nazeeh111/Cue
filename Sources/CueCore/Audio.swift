import Foundation
import AVFoundation
import AppKit
import Speech
import CoreAudio
import ScreenCaptureKit

public enum Transcription: String, CaseIterable, Sendable {
    case apple = "On this Mac"
    case deepgram = "Deepgram Nova-3"
}

/// Selections identify a running process, including its launch date. A terminated
/// or restarted app requires a new selection instead of widening capture.
public struct AudioTarget: Hashable, Identifiable, Sendable {
    public let id: Int32
    public let bundleID: String
    public let name: String
    public let launched: Date

    @MainActor public static func choices() -> [AudioTarget] {
        NSWorkspace.shared.runningApplications.compactMap { app -> AudioTarget? in
            guard app.activationPolicy == .regular, !app.isTerminated,
                  app.processIdentifier != ProcessInfo.processInfo.processIdentifier,
                  let bundle = app.bundleIdentifier, !bundle.isEmpty,
                  let name = app.localizedName.flatMap(Safety.clean), let date = app.launchDate else { return nil }
            return AudioTarget(id:app.processIdentifier,bundleID:bundle,name:name,launched:date)
        }.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }
    @MainActor var running: Bool {
        guard let app = NSRunningApplication(processIdentifier:id) else { return false }
        return !app.isTerminated && app.bundleIdentifier == bundleID && app.launchDate == launched
    }
}

public struct Consent: Sendable {
    public var mic = true { didSet { if mic != oldValue { reset() } } }
    public var system = true { didSet { if system != oldValue { reset() } } }
    public var restrictToApp = false { didSet { if restrictToApp != oldValue { reset() } } }
    public var application: AudioTarget? { didSet { if application != oldValue { reset() } } }
    public var confirmed = false
    public var sendAudio = false { didSet { if sendAudio != oldValue { confirmed = false } } }
    public var engine: Transcription = .apple { didSet { if engine != oldValue { reset() } } }
    public var limitMinutes = 60 { didSet { if limitMinutes != oldValue { reset() } } }
    private mutating func reset() {
        sendAudio = false
        confirmed = false
    }
    public init() {}
    public func validate() throws {
        guard confirmed, mic || system, engine == .apple || sendAudio else { throw CueError.consent }
        guard (1...180).contains(limitMinutes) else { throw CueError.budget }
        if system && restrictToApp {
            guard let application, application.id > 0, !application.bundleID.isEmpty,
                  application.id != ProcessInfo.processInfo.processIdentifier else { throw CueError.application }
        }
    }
}

public struct DeepgramDecoder {
    public let origin: Origin
    public init(_ origin: Origin) { self.origin = origin }
    public func decode(_ message: Data) throws -> [Turn] {
        guard message.count <= 262144 else { throw CueError.invalidResponse }
        struct Result: Decodable {
            struct Channel: Decodable {
                struct Alternative: Decodable {
                    struct Word: Decodable {
                        let speaker: Int?
                        let word: String
                        let punctuated_word: String?
                        let start: Double
                        let end: Double
                    }
                    let transcript: String
                    let words: [Word]?
                }
                let alternatives: [Alternative]
            }
            let type: String
            let channel: Channel?
            let is_final: Bool?
            let start: Double?
            let duration: Double?
            let description: String?
            let err_code: String?
        }
        let data = try JSONDecoder().decode(Result.self,from:message)
        if data.type == "Error" { throw Wire.error([data.err_code,data.description].compactMap{$0}.joined(separator:" ")) }
        guard data.type == "Results", let best = data.channel?.alternatives.first, !best.transcript.trimmed.isEmpty,
              let start = data.start, let duration = data.duration, start >= 0, start < 86400, duration >= 0, duration < 600 else { return [] }
        guard data.is_final == true && origin == .system, let words = best.words, !words.isEmpty else {
            return [Turn(origin,best.transcript,at:start,duration:duration,final:data.is_final == true)]
        }
        var turns = [Turn]()
        for word in words {
            guard word.start >= 0, word.start < 86400, word.end >= word.start, word.end < 86400 else { throw CueError.invalidResponse }
            let name = word.speaker.flatMap { (0..<100).contains($0) ? "Call \($0+1)" : nil } ?? "Call"
            let token = word.punctuated_word ?? word.word
            if let index = turns.indices.last, turns[index].speaker == name {
                turns[index].text += " " + token
                turns[index].end = word.end
            } else {
                let identity = "\(origin.rawValue)-\(Int(word.start*1000))-\(name)"
                turns.append(Turn(origin,token,at:word.start,duration:word.end-word.start,speaker:name,id:identity))
            }
        }
        return turns
    }
}

/// Convert each input with a persistent, channel-specific converter. The destination
/// format is negotiated with SpeechAnalyzer or fixed at 16 kHz 16-bit mono for Nova.
public final class AudioConverter {
    let destination: AVAudioFormat
    private var converter: AVAudioConverter?
    public init(to format: AVAudioFormat) { destination = format }
    public func convert(_ input: AVAudioPCMBuffer) throws -> AVAudioPCMBuffer {
        guard input.frameLength > 0, input.format.sampleRate > 0, input.format.channelCount > 0 else { throw CueError.stopped }
        if input.format == destination { return input }
        if converter?.inputFormat != input.format {
            converter = AVAudioConverter(from:input.format,to:destination)
        }
        // A resampler can return buffered frames with the next input. Reserve a
        // full audio block to avoid constraining the output at callback boundaries.
        let count = ceil(Double(input.frameLength)*destination.sampleRate/input.format.sampleRate) + 4096
        guard let converter, count <= 2_000_000,
              let result = AVAudioPCMBuffer(pcmFormat:destination,frameCapacity:AVAudioFrameCount(count)) else { throw CueError.stopped }
        var supplied = false
        var error: NSError?
        let status = converter.convert(to:result,error:&error) { _,status in
            if supplied { status.pointee = .noDataNow; return nil }
            supplied = true
            status.pointee = .haveData
            return input
        }
        guard status != .error, error == nil else { throw CueError.stopped }
        return result
    }

    /// Finalize a finite input such as the compatibility fixture. Live Pause
    /// intentionally drops the tail instead of forwarding it after consent ends.
    public func drain() throws -> AVAudioPCMBuffer? {
        guard let converter, let tail = AVAudioPCMBuffer(pcmFormat:destination,frameCapacity:8192) else { return nil }
        var error: NSError?
        let status = converter.convert(to:tail,error:&error) { _, flag in flag.pointee = .endOfStream; return nil }
        guard status != .error && error == nil else { throw CueError.stopped }
        self.converter = nil
        return tail
    }
    public static var networkFormat: AVAudioFormat {
        AVAudioFormat(commonFormat:.pcmFormatInt16,sampleRate:16000,channels:1,interleaved:false)!
    }
}

public enum SpeechAssets {
    public static var locale: Locale { Locale(identifier:"en-US") }
    public static func installed() async -> Bool {
        guard SpeechTranscriber.isAvailable else { return false }
        return await SpeechTranscriber.installedLocales.contains { $0.identifier(.bcp47) == "en-US" }
    }
    public static func install() async throws {
        let t = SpeechTranscriber(locale:locale,preset:.progressiveTranscription)
        if let request = try await AssetInventory.assetInstallationRequest(supporting:[t]) {
            try await request.downloadAndInstall()
        }
        guard await installed() else { throw CueError.speech }
    }
}

typealias Report = @Sendable (Result<Turn,Error>) -> Void

final class Lane: @unchecked Sendable {
    let origin: Origin
    let report: Report
    private let buffers = AsyncStream<AVAudioPCMBuffer>.makeStream(bufferingPolicy:.bufferingOldest(80))
    private var work: Task<Void,Never>?
    private var listener: Task<Void,Never>?
    private var socket: URLSessionWebSocketTask?
    private var session: URLSession?
    private var analyzer: SpeechAnalyzer?

    init(origin: Origin, report: @escaping Report) { self.origin = origin; self.report = report }
    func submit(_ buffer: AVAudioPCMBuffer) {
        if case .dropped = buffers.continuation.yield(buffer) { report(.failure(CueError.stopped)) }
    }
    func startApple() async throws {
        guard await SpeechAssets.installed() else { throw CueError.speech }
        let transcriber = SpeechTranscriber(locale:SpeechAssets.locale,preset:.progressiveTranscription)
        let engine = SpeechAnalyzer(modules:[transcriber])
        guard let format = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith:[transcriber]) else { throw CueError.speech }
        try Task.checkCancellation()
        analyzer = engine
        let converter = AudioConverter(to:format)
        let inputs = AsyncStream<AnalyzerInput>.makeStream(bufferingPolicy:.bufferingOldest(80))
        listener = Task { [report,origin] in
            do {
                for try await part in transcriber.results {
                    try Task.checkCancellation()
                    let start = part.range.start.seconds, end = part.range.end.seconds
                    guard start.isFinite, end.isFinite else { continue }
                    report(.success(Turn(origin,String(part.text.characters),at:start,duration:end-start,final:part.isFinal)))
                }
            } catch { if !Task.isCancelled { report(.failure(CueError.speech)) } }
        }
        try await engine.start(inputSequence:inputs.stream)
        try Task.checkCancellation()
        work = Task { [buffers,report] in
            defer { inputs.continuation.finish() }
            do {
                for await b in buffers.stream {
                    try Task.checkCancellation()
                    let pcm = try converter.convert(b)
                    if pcm.frameLength > 0, case .dropped = inputs.continuation.yield(AnalyzerInput(buffer:pcm)) {
                        throw CueError.stopped
                    }
                }
            } catch { if !Task.isCancelled { report(.failure(error)) } }
        }
    }
    func startStreaming(_ token: String) throws {
        var request = URLRequest(url:URL(string:"wss://api.deepgram.com/v1/listen?model=nova-3&language=en-US&encoding=linear16&sample_rate=16000&channels=1&diarize=true&punctuate=true&interim_results=true&endpointing=400")!)
        request.setValue("Token \(token)",forHTTPHeaderField:"Authorization")
        let session = Transport.ephemeral()
        self.session = session
        let task = session.webSocketTask(with:request)
        task.maximumMessageSize = 262144
        socket = task
        task.resume()
        let decoder = DeepgramDecoder(origin)
        let converter = AudioConverter(to:AudioConverter.networkFormat)
        listener = Task { [report] in
            do {
                while !Task.isCancelled {
                    let msg = try await task.receive()
                    let data: Data
                    switch msg {
                    case .string(let s): data = Data(s.utf8)
                    case .data(let d): data = d
                    @unknown default: throw CueError.invalidResponse
                    }
                    for turn in try decoder.decode(data) { try Task.checkCancellation(); report(.success(turn)) }
                }
            } catch {
                guard !Task.isCancelled else { return }
                if let response = task.response as? HTTPURLResponse, response.statusCode != 101 {
                    do { try CueError.check(response) } catch { report(.failure(error)); return }
                }
                report(.failure(error))
            }
        }
        work = Task { [buffers,report] in
            do {
                for await b in buffers.stream {
                    try Task.checkCancellation()
                    let pcm = try converter.convert(b)
                    if pcm.frameLength == 0 { continue }
                    guard let samples = pcm.int16ChannelData?[0] else { throw CueError.stopped }
                    let data = Data(bytes:samples,count:Int(pcm.frameLength)*2)
                    try await task.send(.data(data))
                }
            } catch { if !Task.isCancelled { report(.failure(error)) } }
        }
    }
    #if CUE_SPEECH_TRIAL
    // A finite on-disk synthetic feed can flush the analyzer after the last frame.
    // Live Pause still cancels immediately, without draining buffered speech.
    func finishTrial() async throws {
        buffers.continuation.finish()
        await work?.value
        try await analyzer?.finalizeAndFinishThroughEndOfInput()
        await listener?.value
    }
    #endif
    func stop() {
        buffers.continuation.finish()
        listener?.cancel()
        work?.cancel()
        socket?.cancel(with:.goingAway,reason:nil)
        session?.invalidateAndCancel()
        if let analyzer { Task { await analyzer.cancelAndFinishNow() } }
    }
}

private final class SystemSound: NSObject, SCStreamOutput, SCStreamDelegate, @unchecked Sendable {
    let lane: Lane
    init(_ lane: Lane) { self.lane = lane }
    func stream(_ stream: SCStream, didStopWithError error: Error) { lane.report(.failure(CueError.stopped)) }
    func stream(_ stream: SCStream,didOutputSampleBuffer sample: CMSampleBuffer, of type: SCStreamOutputType) {
        guard type == .audio, sample.isValid, sample.numSamples > 0, let descriptor = sample.formatDescription,
              let asbd = CMAudioFormatDescriptionGetStreamBasicDescription(descriptor),
              let format = AVAudioFormat(streamDescription:asbd),
              let copy = AVAudioPCMBuffer(pcmFormat:format,frameCapacity:AVAudioFrameCount(sample.numSamples)) else { return }
        copy.frameLength = copy.frameCapacity
        let status = CMSampleBufferCopyPCMDataIntoAudioBufferList(sample,at:0,frameCount:Int32(sample.numSamples),into:copy.mutableAudioBufferList)
        guard status == noErr else { lane.report(.failure(CueError.stopped)); return }
        lane.submit(copy)
    }
}

@MainActor public final class Capture {
    private var mic: AVAudioEngine?
    private var stream: SCStream?
    private var output: SystemSound?
    private var lanes = [Lane]()
    private var deviceObserver: NSObjectProtocol?
    private var outputID: AudioDeviceID?
    private var application: AudioTarget?
    private var current: UUID?
    private var deadline: TimeInterval = 0
    private var callback: ((Result<Turn,Error>) -> Void)?
    public init() {}
    public var running: Bool { current != nil }

    private static func device() -> AudioDeviceID? {
        var address = AudioObjectPropertyAddress(mSelector:kAudioHardwarePropertyDefaultOutputDevice,
                                                  mScope:kAudioObjectPropertyScopeGlobal,mElement:kAudioObjectPropertyElementMain)
        var result = AudioDeviceID(0)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        let status = AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject),&address,0,nil,&size,&result)
        return status == noErr ? result : nil
    }
    nonisolated static func interruption(now: Double, deadline: Double, expectedOutput: AudioDeviceID?,
                                         currentOutput: AudioDeviceID?, selectedAppRunning: Bool?) -> CueError? {
        if now >= deadline { return .budget }
        if let expectedOutput, expectedOutput != currentOutput { return .stopped }
        if selectedAppRunning == false { return .application }
        return nil
    }
    public func check() {
        guard running else { return }
        let error = Self.interruption(now:ProcessInfo.processInfo.systemUptime,deadline:deadline,expectedOutput:outputID,
                                      currentOutput:outputID == nil ? nil : Self.device(),selectedAppRunning:application?.running)
        if let error { fail(error) }
    }
    private func fail(_ error: Error) {
        let report = callback
        stop()
        report?(.failure(error))
    }

    public func start(_ settings: Consent, offset: Double = 0,
                      callback: @escaping (Result<Turn,Error>) -> Void) async throws {
        try settings.validate()
        stop()
        let id = UUID()
        current = id
        deadline = ProcessInfo.processInfo.systemUptime + Double(settings.limitMinutes * 60)
        self.callback = callback
        let report: Report = { [weak self] value in
            Task { @MainActor in
                guard let self, self.current == id else { return }
                switch value {
                case .failure(let e): self.fail(e)
                case .success(var turn):
                    turn.start += offset
                    turn.end += offset
                    turn.id = "\(id.uuidString)-\(turn.id)"
                    callback(.success(turn))
                }
            }
        }
        func validate() throws { try Task.checkCancellation(); guard current == id else { throw CancellationError() } }
        do {
            if settings.mic {
                guard await AVCaptureDevice.requestAccess(for:.audio) else { throw CueError.permission }
            }
            try validate()
            // Resolve the approved inputs before opening a streaming connection.
            var audioFilter: SCContentFilter?
            if settings.system {
                let content = try await SCShareableContent.excludingDesktopWindows(true,onScreenWindowsOnly:true)
                try validate()
                guard let display = content.displays.first else { throw CueError.permission }
                if settings.restrictToApp {
                    guard let target = settings.application, target.running,
                          let app = content.applications.first(where:{ $0.processID == target.id && $0.bundleIdentifier == target.bundleID }) else {
                        throw CueError.application
                    }
                    application = target
                    audioFilter = SCContentFilter(display:display,including:[app],exceptingWindows:[])
                } else {
                    let own = content.applications.filter { $0.processID == ProcessInfo.processInfo.processIdentifier }
                    audioFilter = SCContentFilter(display:display,excludingApplications:own,exceptingWindows:[])
                }
            }
            let token = settings.engine == .deepgram ? try Credential.streaming.read() : nil
            for origin: Origin in [.microphone,.system] where (origin == .microphone ? settings.mic : settings.system) {
                let lane = Lane(origin:origin,report:report)
                lanes.append(lane)
                switch settings.engine {
                case .apple: try await lane.startApple()
                case .deepgram:
                    guard let token else { throw CueError.credentials }
                    try lane.startStreaming(token)
                }
                try validate()
            }
            if let lane = lanes.first(where:{ $0.origin == .system }) {
                guard let filter = audioFilter, application?.running != false else { throw CueError.application }
                let config = SCStreamConfiguration()
                config.capturesAudio = true
                config.excludesCurrentProcessAudio = true
                config.sampleRate = 48000
                config.channelCount = 1
                config.width = 2; config.height = 2
                config.minimumFrameInterval = CMTime(value:1,timescale:1)
                let sink = SystemSound(lane)
                let live = SCStream(filter:filter,configuration:config,delegate:sink)
                // No screen output is registered for audio capture.
                try live.addStreamOutput(sink,type:.audio,sampleHandlerQueue:DispatchQueue(label:"Cue.system"))
                output = sink
                stream = live
                outputID = Self.device()
                try await live.startCapture()
                if current != id || Task.isCancelled { try? await live.stopCapture(); throw CancellationError() }
            }
            if let lane = lanes.first(where:{ $0.origin == .microphone }) {
                let engine = AVAudioEngine()
                let node = engine.inputNode
                let format = node.outputFormat(forBus:0)
                guard format.sampleRate > 0, format.channelCount > 0 else { throw CueError.stopped }
                node.installTap(onBus:0,bufferSize:2048,format:format) { buffer,_ in
                    guard let copy = buffer.copy() as? AVAudioPCMBuffer else { report(.failure(CueError.stopped)); return }
                    lane.submit(copy)
                }
                mic = engine
                engine.prepare()
                try engine.start()
                deviceObserver = NotificationCenter.default.addObserver(forName:.AVAudioEngineConfigurationChange,object:engine,queue:.main) { _ in
                    report(.failure(CueError.stopped))
                }
            }
            try validate()
        } catch {
            if current == id { stop() }
            throw error
        }
    }
    public func stop() {
        current = nil
        callback = nil
        if let deviceObserver { NotificationCenter.default.removeObserver(deviceObserver) }
        deviceObserver = nil
        mic?.inputNode.removeTap(onBus:0)
        mic?.stop()
        mic = nil
        lanes.forEach { $0.stop() }
        lanes.removeAll()
        if let stream { Task { try? await stream.stopCapture() } }
        stream = nil
        output = nil
        outputID = nil
        application = nil
    }
}
