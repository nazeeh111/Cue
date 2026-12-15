import Foundation
import CueCore

extension Check {
    /// Time-compressed event replay. The only actual clock metric is synchronous
    /// decision time after a completed turn, excluding display, ASR and the network.
    static func soak(minutes: Int) throws {
        guard (1...360).contains(minutes) else { throw Failure.missingInput }
        let zero = Date()
        var m = Meeting()
        m.retention = 15*60
        var latencies = [Double]()
        var personal = 0, answers = 0, corrections = 0, conflicts = 0, leaks = 0, bad = 0, repeats = 0
        for n in 0..<minutes {
            let start = 60.0*Double(n)
            let topic = "Pilot\(n)"
            func t(_ s: Double) -> Date { zero.addingTimeInterval(start+s) }
            func ingest(_ channel: Origin,_ words: String,_ offset: Double,_ length: Double = 2) {
                m.tick(at:t(offset))
                m.ingest(Turn(channel,words,at:start+offset,duration:length,speaker:channel == .system ? "Call 1" : "You"),at:t(offset))
            }
            func publish(_ words: String,_ offset: Double) {
                m.replace(Document(key:"status",origin:.github,label:"Release.md",text:words,date:t(offset)),at:t(offset))
            }
            m.dismiss(at:t(0))
            publish("The team shipped \(topic) on Friday.",0)
            ingest(.system,"Background noise.",1)
            ingest(.microphone,"I built the \(topic) index.",4,4)
            let q = "What did you build for \(topic) and what did the team ship?"
            let started = DispatchTime.now().uptimeNanoseconds
            ingest(.system,q,7,4)
            latencies.append(Double(DispatchTime.now().uptimeNanoseconds-started)/1e6)
            if m.visible?.words == "I built the \(topic) index. The team shipped \(topic) on Friday." { answers += 1 }
            if m.visible?.evidence.first?.origin == .microphone && m.visible?.evidence.last?.origin == .github { personal += 1 }
            let before = m.changes
            ingest(.system,q,12)
            if m.changes == before { repeats += 1 }
            publish("The team plans to ship \(topic) on Monday.",15)
            if m.visible?.kind == .correction && m.visible?.words == "I built the \(topic) index. The team plans to ship \(topic) on Monday." {
                corrections += 1
            }
            publish("The team shipped \(topic) on Tuesday.",6)
            if m.visible?.words.contains("Tuesday") == true { bad += 1 }
            m.hide(true)
            ingest(.system,"The team shipped \(topic) yesterday.",18)
            if m.visible != nil { leaks += 1 }
            m.hide(false)
            if m.visible?.kind == .clarify && m.visible?.evidence.count == 2 { conflicts += 1 }
            ingest(.system,"Correction, the team plans to ship \(topic) on Monday.",23)
            ingest(.system,"What is the status of Missing\(n)?",32)
            if m.visible?.kind != .clarify { bad += 1 }
            m.pause()
            let count = m.turns.count
            ingest(.system,q,40)
            if m.turns.count != count || m.visible != nil { leaks += 1 }
            m.resume()
            ingest(.system,"Thanks everyone.",51)
            ingest(.microphone,"I will check \(topic) later.",56)
        }
        latencies.sort()
        func p(_ percentile: Double) -> String { String(format:"%.3f",latencies[Int(Double(minutes-1)*percentile)]) }
        print("Compressed minutes \(minutes) · exact \(answers) · personal/team \(personal) · corrections \(corrections) · clarifications \(conflicts)")
        print("Duplicates suppressed \(repeats) · updates \(m.changes) · overlaps \(m.interruptions) · retained turns \(m.turns.count) · stale or unsafe \(bad) · visible when hidden/paused \(leaks)")
        print("Decision p50 \(p(0.5)) ms · p95 \(p(0.95)) ms · provider requests 0")
        guard [answers,personal,corrections,conflicts,repeats].allSatisfy({ $0 == minutes }), leaks == 0, bad == 0 else { throw Failure.mismatch }
    }
}
