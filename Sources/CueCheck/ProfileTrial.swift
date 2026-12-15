import Foundation
import CueCore

extension Check {
    /// Alternate workspaces on the same meeting object. No demonstration data
    /// or open-ended model output can satisfy the exact wording checks.
    static func personal() throws {
        var session = Meeting()
        var attempts = 0, passed = 0, expectedAnswers = 0, correctAnswers = 0
        var crossovers = 0, unsupported = 0
        for field in [true,false] {
            let project = field ? "Prairie" : "Harbor"
            let forbidden = field ? "harbor" : "prairie"
            let tool = field ? "Python" : "Swift"
            let area = field ? "geology" : "statistics"
            let role = field ? "Field engineer" : "Data analyst"
            let technique = field ? "I repeat the survey at a second site." : "I rerun the fit with a held-out dataset."
            let design = "I designed the \(project) map."
            let plan = "The team plans to ship \(project) on Thursday."
            let introduction = "I work on \(project). I lead the \(area) group."
            var profile = Profile()
            profile.name = "Alex"
            profile.workspace = project
            profile.role = role
            profile.introduction = introduction
            profile.focus = "I’m reviewing the \(project) pilot."
            profile.facts = [design, plan, "I use \(tool) for analysis.", "I studied \(area)."].joined(separator:"\n")
            profile.excluded = "staff contract"
            profile.aliases = "Meadow = \(project)"
            profile.points = [
                TalkingPoint("How do you check your work? | What's your validation process?", technique, short:"I repeat the test."),
                TalkingPoint("Who built the \(project) dashboard?", "I built the \(project) dashboard.")
            ]
            session.apply(try profile.validated())
            func check(_ query: String, _ expected: String?, minimum: Int = 1) {
                attempts += 1
                session.ask(query,force:true,remote:true)
                guard let line = session.visible else { print("Missing · \(query)"); return }
                let result = ([line.words] + line.evidence.map(\.quote) + line.prior.map(\.quote)).joined(separator:" ").lowercased()
                if result.contains(forbidden) { crossovers += 1 }
                let ok: Bool
                if let expected {
                    expectedAnswers += 1
                    ok = line.kind == .answer && line.words == expected && line.evidence.count >= minimum
                    if ok { correctAnswers += 1 }
                } else {
                    ok = line.kind == .clarify && line.words.hasSuffix("?") && line.evidence.count >= minimum
                }
                if ok { passed += 1 }
                else {
                    if line.kind != .clarify { unsupported += 1 }
                    print("Miss · \(query) → \(line.words) · \(line.evidence.count) sources")
                }
            }
            check("Could you introduce yourself?", introduction)
            check("What is your role?", "My role is \(role).")
            check("What are you working on right now?", profile.focus)
            check("Which tools do you use?", "I use \(tool) for analysis.")
            check("What did you study?", "I studied \(area).")
            check("What did you design for Meadow?", design)
            check("When will the team ship Meadow?", plan)
            check("What did you design for Meadow and what did the team ship?", design+" "+plan,minimum:2)
            check("What's your validation process?", technique)
            check("Tell me about the staff contract.", nil,minimum:0)
            check("What did I design for Meadow?", nil,minimum:0)
            check("Who built the \(project) dashboard?", "I built the \(project) dashboard.")
            session.ingest(Turn(.system,"Morgan built the \(project) dashboard.",at:1,speaker:"Visitor"))
            check("Who built the \(project) dashboard?", nil,minimum:2)
            session.ingest(Turn(.system,"Alex did not design the \(project) map.",at:4,speaker:"Visitor"))
            check("What did you design for Meadow?", nil,minimum:2)
            profile.length = .quick
            session.apply(try profile.validated())
            check("Tell us about yourself.", "I work on \(project).")
            check("How do you check your work?", "I repeat the test.")
        }
        print("Workspace switches · \(passed)/\(attempts) · exact \(correctAnswers)/\(expectedAnswers) · clarifications \(passed-correctAnswers)/\(attempts-expectedAnswers) · unexpected assertions \(unsupported) · crossover \(crossovers)")
        guard passed == attempts && crossovers == 0 else { throw Failure.mismatch }
    }
}
