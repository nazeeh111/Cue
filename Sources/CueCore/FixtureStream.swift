#if DEBUG
import Foundation
import AVFoundation

/// Developer-only, finite file input into the same two on-device recognizers.
/// This path never opens an audio device, a network connection or the Keychain.
public enum FixtureStream {
    public enum Event: Sendable {
        case submitted(seconds: Double, nanos: UInt64)
        case transcript(Turn, nanos: UInt64)
    }

    public static func play(_ source: URL) -> AsyncThrowingStream<Event,Error> {
        let pair = AsyncThrowingStream<Event,Error>.makeStream(bufferingPolicy:.bufferingOldest(1024))
        let pump = Task.detached(priority:.userInitiated) {
            do {
                try await read(source,pair.continuation)
                pair.continuation.finish()
            } catch { pair.continuation.finish(throwing:error) }
        }
        pair.continuation.onTermination = { _ in pump.cancel() }
        return pair.stream
    }

    private static func read(_ url: URL, _ output: AsyncThrowingStream<Event,Error>.Continuation) async throws {
        guard url.isFileURL, ["synthetic.wav","noise.wav"].contains(url.lastPathComponent) else { throw CueError.invalid }
        let file = try AVAudioFile(forReading:url,commonFormat:.pcmFormatFloat32,interleaved:false)
        guard file.processingFormat.channelCount == 2, file.processingFormat.sampleRate == 16000,
              file.length > 0, file.length < 16000*60,
              let mono = AVAudioFormat(standardFormatWithSampleRate:16000,channels:1),
              let block = AVAudioPCMBuffer(pcmFormat:file.processingFormat,frameCapacity:1280) else { throw CueError.invalid }
        let channels = [Origin.microphone,Origin.system].map { side in
            Lane(origin:side) { event in
                switch event {
                case .failure(let error): output.finish(throwing:error)
                case .success(let turn):
                    let sent = output.yield(.transcript(turn,nanos:DispatchTime.now().uptimeNanoseconds))
                    if case .dropped = sent { output.finish(throwing:CueError.stopped) }
                }
            }
        }
        defer { for lane in channels { lane.stop() } }
        for lane in channels { try Task.checkCancellation(); try await lane.startApple() }
        var target = DispatchTime.now().uptimeNanoseconds
        while file.framePosition < file.length {
            try Task.checkCancellation()
            try file.read(into:block,frameCount:1280)
            guard block.frameLength > 0, let channelsIn = block.floatChannelData else { throw CueError.invalid }
            target += UInt64(block.frameLength)*62500
            let now = DispatchTime.now().uptimeNanoseconds
            if target > now { try await Task.sleep(nanoseconds:target-now) }
            else if now-target > 160_000_000 { target = now }
            let sent = output.yield(.submitted(seconds:Double(file.framePosition)/16000,nanos:DispatchTime.now().uptimeNanoseconds))
            if case .dropped = sent { throw CueError.stopped }
            for (index,lane) in channels.enumerated() {
                guard let buffer = AVAudioPCMBuffer(pcmFormat:mono,frameCapacity:block.frameLength),
                      let channel = buffer.floatChannelData?[0] else { throw CueError.invalid }
                buffer.frameLength = block.frameLength
                channel.update(from:channelsIn[index],count:Int(block.frameLength))
                lane.submit(buffer)
            }
        }
        for lane in channels { try await lane.finishTrial() }
    }
}
#endif
