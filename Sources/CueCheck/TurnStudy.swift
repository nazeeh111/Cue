import Foundation
import CueCore

extension Check {
    static func turnStudy() throws {
        var desk = Meeting()
        let start = Date()
        var premature = 0, complete = 0, duplicates = 0
        for n in 0..<90 {
            let seconds = Double(n*60)
            let date = start.addingTimeInterval(seconds)
            desk.dismiss(at:date.addingTimeInterval(-35))
            desk.tick(at:date)
            desk.ingest(Turn(.microphone,"I built the index.",at:seconds),at:date)
            desk.ingest(Turn(.system,"The team shipped search.",at:seconds+2),at:date.addingTimeInterval(2))
            func send(_ text: String,_ final: Bool,_ when: Double) {
                desk.ingest(Turn(.system,text,at:seconds+5,duration:when-5,
                                  id:"remote-\(n)",final:final),at:date.addingTimeInterval(when))
            }
            send("What did you build?",false,7)
            send("What did you build and",false,8)
            send("What did you build?",false,9)
            if desk.reply != nil { premature += 1 }
            send("What did you build and what did the team ship?",true,11)
            if desk.visible?.words == "I built the index. The team shipped search." { complete += 1 }
            let shown = desk.changes
            send("WHAT DID YOU BUILD AND WHAT DID THE TEAM SHIP",true,12)
            if desk.changes == shown { duplicates += 1 }
        }
        print("Cue · 90 cycles · \(premature) premature · \(complete) complete · \(duplicates) duplicate endings suppressed · \(desk.changes) visible changes")
        if premature > 0 || complete != 90 || duplicates != 90 { throw Failure.mismatch }
    }
}
