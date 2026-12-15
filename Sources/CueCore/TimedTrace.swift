#if DEBUG
import Foundation

extension FixtureStream {
    private struct Row: Decodable, Sendable {
        let lane: Int
        let start, end, submitted: Double
        let text: String
    }

    /// Replay measured final events on a second Mac that lacks speech assets.
    /// No recognition happens here. Keep the buffered clock independent of UI work.
    public static func replay(_ source: URL) throws -> AsyncThrowingStream<Event,Error> {
        guard source.isFileURL, ["synthetic.json","noise.json"].contains(source.lastPathComponent)
        else { throw CueError.invalid }
        let rows = try JSONDecoder().decode([Row].self,from:Data(contentsOf:source))
        guard rows.map(\.lane) == [0,1,0,1,1,0,1],
              rows.allSatisfy({ $0.start >= 0 && $0.start < $0.end && $0.end <= $0.submitted &&
                                $0.submitted <= 24 && Safety.clean($0.text) == $0.text }),
              rows.map(\.submitted) == rows.map(\.submitted).sorted() else { throw CueError.invalid }
        let pair = AsyncThrowingStream<Event,Error>.makeStream(bufferingPolicy:.bufferingOldest(720))
        let timer = Task.detached(priority:.userInitiated) {
            defer { pair.continuation.finish() }
            let start = DispatchTime.now().uptimeNanoseconds
            var index = 0
            for frame in 0...600 {
                let target = start + UInt64(frame)*40_000_000
                let now = DispatchTime.now().uptimeNanoseconds
                if now < target { try? await Task.sleep(nanoseconds:target-now) }
                if Task.isCancelled { return }
                let stamp = DispatchTime.now().uptimeNanoseconds
                let seconds = Double(frame)/25
                pair.continuation.yield(.submitted(seconds:seconds,nanos:stamp))
                while index < rows.count && rows[index].submitted <= seconds {
                    let event = rows[index]
                    let turn = Turn(event.lane == 0 ? .microphone : .system,event.text,at:event.start,
                                    duration:event.end-event.start)
                    pair.continuation.yield(.transcript(turn,nanos:stamp))
                    index += 1
                }
                if index == rows.count { break }
            }
        }
        pair.continuation.onTermination = { _ in timer.cancel() }
        return pair.stream
    }
}
#endif
