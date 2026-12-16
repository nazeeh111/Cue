import Foundation

extension Profile {
    /// An invented workspace that can be inspected without turning on recording.
    /// It is a draft until the user explicitly activates it.
    public static func example() -> Profile {
        var result = Profile()
        result.name = "Sam"
        result.workspace = "Example · Orchard"
        result.role = "Product engineer"
        result.introduction = "I build search tools for small research teams. I focus on making results easier to check."
        result.focus = "I’m testing the new index with a small pilot group."
        result.facts = "I designed the Orchard index.\nThe team plans to ship Orchard on Monday."
        result.aliases = "Garden = Orchard"
        result.excluded = "Internal forecast"
        result.points = [
            TalkingPoint("How do you test a change? | What does your test process look like?",
                         "I start with a case we got wrong and check it against an expected result. Then I try a harder example.",
                         short:"I start with a case we got wrong."),
            TalkingPoint("How do you handle disagreement? | How do you resolve a disagreement?",
                         "I ask what evidence would change each person’s mind. Then we test the smallest point of disagreement.",
                         short:"I ask what would change each person’s mind.")
        ]
        result.points[0].detail = "I ask a teammate to try the same steps without seeing my solution.\nIf our results differ, I look for the first step where we took different paths."
        return result
    }

    /// Read a contiguous Q / A / optional Short block. Filtered or missing
    /// lines must never reconnect one person's question to another answer.
    public func importAnswers(_ text: String) throws -> [TalkingPoint] {
        guard text.utf8.count <= 80_000 else { throw CueError.tooLarge }
        let parsed = Document(key:"draft",origin:.document,label:"Answer draft",text:text)
        let rows = Dictionary(uniqueKeysWithValues:parsed.citations.map { ($0.line,$0.quote) })
        var output = [TalkingPoint]()
        var seen = Set(points.map { canonical($0.question) })
        func read(_ line: Int,_ field: String) -> String? {
            guard let original = rows[line], original.lowercased().hasPrefix(field+":") else { return nil }
            let content = String(original.dropFirst(field.count+1)).trimmed
            guard !content.isEmpty, !blocks(content), !Self.releaseLanguage(content) else { return nil }
            return content
        }
        for n in rows.keys.sorted() {
            guard let question = read(n,"q"), let answer = read(n+1,"a"),
                  question.count <= 350, answer.count <= 178, points.count+output.count < 100,
                  seen.insert(canonical(question)).inserted else { continue }
            let short = read(n+2,"short") ?? ""
            var card = TalkingPoint(question,answer,short:short.count <= 110 ? short : "")
            card.enabled = false
            output.append(card)
        }
        guard !output.isEmpty else { throw ProfileProblem.importFormat }
        return output
    }
}
