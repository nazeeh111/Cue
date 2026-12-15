import Foundation

/// A provider can finalize several segments before it detects the end of
/// speaking. Leave those segments on the transcript's provisional line until
/// the endpoint, a tagged speaker change or a confirmed utterance boundary.
struct StreamingTurns {
    private struct Header: Decodable {
        let type: String
        let is_final, speech_final: Bool?
        let last_word_end: Double?
    }

    private let decoder: DeepgramDecoder
    private var pending: Turn?
    private var latestPart: String?
    private var discardToBoundary = false
    init(_ side: Origin) { decoder = DeepgramDecoder(side) }

    static func endpoint(for side: Origin) -> URL {
        let base = "wss://api.deepgram.com/v1/listen?model=nova-3&language=en-US&encoding=linear16&sample_rate=16000&channels=1"
        let settings = "&punctuate=true&interim_results=true&endpointing=400&utterance_end_ms=1000&mip_opt_out=true"
        // A microphone channel never needs a billed remote speaker classifier.
        return URL(string:base + settings + (side == .system ? "&diarize_model=v1" : ""))!
    }

    private mutating func finish() -> [Turn] {
        defer { pending = nil; latestPart = nil; discardToBoundary = false }
        guard let pending, !discardToBoundary else { return [] }
        return [pending]
    }
    mutating func decode(_ data: Data) throws -> [Turn] {
        guard data.count <= 262144 else { throw CueError.invalidResponse }
        let header = try JSONDecoder().decode(Header.self,from:data)
        if header.type == "UtteranceEnd" {
            guard let end = header.last_word_end, end >= 0, end+0.05 >= (pending?.end ?? 0) else { return [] }
            return finish()
        }
        let turns = try decoder.decode(data)
        guard header.type == "Results" else { return [] }
        let boundary = header.speech_final == true || header.speech_final == nil && header.is_final == true
        if discardToBoundary {
            if boundary { _ = finish() }
            return []
        }
        guard header.is_final == true else {
            guard var display = turns.first else { return [] }
            if let previous = pending {
                display.text = previous.text + " " + display.text
                display.start = previous.start
            }
            display.final = false
            return [display]
        }
        var results = [Turn]()
        for next in turns {
            if let prior = pending, prior.speaker != next.speaker || next.start - prior.end > 1.0 {
                results += finish()
            }
            if let prior = pending {
                if next.id == prior.id { pending = next }
                else if next.id != latestPart {
                    pending?.text = prior.text + " " + next.text
                    pending?.end = max(prior.end,next.end)
                }
            } else { pending = next }
            latestPart = next.id
            if let current = pending, Safety.clean(current.text) == nil {
                // Do not salvage a later fragment from an excluded utterance.
                pending = nil
                latestPart = nil
                discardToBoundary = true
                results.append(Turn(decoder.origin,"",at:current.start,final:false))
                break
            }
        }
        if boundary { results += finish() }
        else if var part = pending { part.final = false; results.append(part) }
        return results
    }
}
