import Foundation
import CueCore

extension Check {
    /// A public development set. These are examples for regression testing,
    /// not a held-out accuracy estimate.
    static func detection(_ file: URL) throws {
        var tp = 0, fp = 0, fn = 0, tn = 0
        let rows = try String(contentsOf:file,encoding:.utf8).split(separator:"\n")
        for (index,row) in rows.enumerated() {
            let fields = row.split(separator:"\t")
            guard (2...3).contains(fields.count), ["Q","N"].contains(fields[0]), !fields[1].isEmpty else { throw Failure.badReplay }
            let weight = fields.count == 2 ? 1 : Int(fields[2]) ?? 0
            guard (1...10_000).contains(weight) else { throw Failure.badReplay }
            let expected = fields[0] == "Q"
            let result = Grounding.isQuestion(String(fields[1]))
            switch (expected,result) {
            case (true,true): tp += weight
            case (true,false): fn += weight
            case (false,true): fp += weight
            case (false,false): tn += weight
            }
            if expected != result { print("Mismatch at row \(index+1)") }
        }
        print("Cue · TP \(tp) · FP \(fp) · FN \(fn) · TN \(tn)")
        guard tp > 0, tn > 0 else { throw Failure.mismatch }
    }
}
