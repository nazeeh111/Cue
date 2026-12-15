import Foundation
import CueCore

extension Check {
    private struct ContinuousCycle: Decodable {
        struct Heard: Decodable {
            let lane: Int
            let start, end, submitted: Double
            let text: String
        }
        let offset, questionEnd: Double
        let noise: Bool
        let heard: [Heard]
    }

    /// Feed the finals exactly as delivered. Only the note update is injected.
    /// Reset between repeated exchanges so a missed line cannot borrow a fact
    /// from the previous cycle. The speech analyzers ran uninterrupted.
    static func continuous(_ file: URL) throws {
        let data = try Data(contentsOf:file)
        guard data.count < 10_000_000 else { throw Failure.missingInput }
        let cycles = try JSONDecoder().decode([ContinuousCycle].self,from:data)
        guard (2...240).contains(cycles.count), cycles.count % 2 == 0 else { throw Failure.badReplay }
        let firstLine = Rehearsal.contribution + " " + Rehearsal.first
        let expected = Rehearsal.expected
        var passed = true
        for singleCaller in [true,false] {
            for noisy in [false,true] {
                let group = cycles.filter { $0.noise == noisy }
                var initial = 0, revised = 0, conflicts = 0, selfFixes = 0, exports = 0
                var overlaps = 0, changes = 0, wrongAnswers = 0, suppressed = 0
                var latencies = [Double]()
                for sample in group {
                    var m = Meeting()
                    let base = Date()
                    func clock(_ when: Double) -> Date { base.addingTimeInterval(when - sample.offset) }
                    m.replace(Rehearsal.note(Rehearsal.first,at:base),at:base)
                    var injected = false, caught = false, recovered = false, answered = false
                    var last = sample.offset
                    let revisionTime = sample.offset + 7.8
                    func revise() {
                        let stamp = clock(revisionTime)
                        m.tick(at:stamp)
                        m.replace(Rehearsal.note(Rehearsal.revision,at:stamp),at:stamp)
                        if m.visible?.kind == .correction && m.visible?.words == expected &&
                            m.visible?.prior.contains(where:{ $0.quote == Rehearsal.first }) == true &&
                            m.visible?.evidence.last?.line == 3 { revised += 1 }
                        injected = true
                    }
                    for item in sample.heard {
                        guard item.start.isFinite, item.end.isFinite, item.submitted.isFinite,
                              item.lane == 0 || item.lane == 1, item.end >= item.start,
                              item.submitted >= 0 else { throw Failure.badReplay }
                        if !injected && item.submitted >= revisionTime { revise() }
                        last = item.submitted
                        let before = DispatchTime.now().uptimeNanoseconds
                        let speaker = item.lane == 0 ? "You" : (singleCaller ? "Call 1" : "Call")
                        let turn = Turn(item.lane == 0 ? .microphone : .system,item.text,at:item.start,
                                        duration:item.end-item.start,speaker:speaker)
                        m.tick(at:clock(last))
                        m.ingest(turn,at:clock(last))
                        let ms = Double(DispatchTime.now().uptimeNanoseconds - before)/1e6
                        guard let reply = m.visible else { continue }
                        if !injected && !answered && reply.words == firstLine &&
                            reply.evidence.first?.origin == .microphone && reply.evidence.last?.line == 3 {
                            answered = true
                            initial += 1
                            latencies.append((item.submitted-sample.questionEnd)*1000 + ms)
                        }
                        if injected && reply.kind == .clarify && reply.evidence.count >= 2 &&
                            reply.evidence.contains(where:{ $0.quote.lowercased().contains("yesterday") }) {
                            caught = true
                        }
                        if caught && reply.words == expected && reply.kind == .correction { recovered = true }
                        if injected && reply.words == firstLine { wrongAnswers += 1 }
                    }
                    if !injected { revise() }
                    if caught { conflicts += 1 }
                    if recovered { selfFixes += 1 }
                    m.tick(at:clock(last+6))
                    if m.visible?.words == "I designed the export panel." && m.visible?.evidence.first?.origin == .microphone {
                        exports += 1
                    }
                    changes += m.changes
                    suppressed += m.suppressed
                    overlaps += m.interruptions
                    if sample.heard.count != 7 || m.interruptions != 3 { passed = false }
                }
                latencies.sort()
                func percentile(_ p: Double) -> String {
                    guard !latencies.isEmpty else { return "unavailable" }
                    return String(format:"%.1f",latencies[Int(p * Double(latencies.count-1))])
                }
                print("\(singleCaller ? "Known caller" : "Mixed call") · \(noisy ? "noise" : "clean") · \(group.count) cycles")
                print("Initial \(initial) · note correction \(revised) · dispute \(conflicts) · spoken correction \(selfFixes) · export \(exports)")
                print("Overlaps \(overlaps) · visible changes \(changes) · suppressed \(suppressed) · superseded Friday \(wrongAnswers)")
                print("First grounded line in audio time + decision · n \(latencies.count) · median \(percentile(0.5)) ms · p95 \(percentile(0.95)) ms")
                let n = group.count
                if n != cycles.count / 2 || wrongAnswers != 0 || initial != n || revised != n ||
                    conflicts != n || selfFixes != (singleCaller ? n : 0) || exports != n { passed = false }
            }
        }
        // Report every condition even when one fails. A single successful
        // exchange must not mask a missed question or a stale revision.
        if !passed { throw Failure.mismatch }
    }
}
