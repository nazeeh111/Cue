import Foundation

/// A longer answer is composed only of approved wording and current, attributable
/// sentences. Keep each sentence attached to proof, including after a correction.
public struct SupportingLine: Equatable, Sendable {
    public let words: String
    public let source: Citation
}

extension TalkingPoint {
    public var detailLines: [String] {
        (detail ?? "").components(separatedBy:.newlines).map(\.trimmed).filter { !$0.isEmpty }
    }
    public func detailIssue(in profile:Profile) -> String? {
        let rows = detailLines
        guard rows.count <= 4, (detail ?? "").utf8.count <= 3600,
              rows.allSatisfy({ $0.count <= 200 }) else { return "Use up to four lines of 200 characters each." }
        if rows.contains(where:{ Safety.clean($0) == nil || profile.blocks($0) }) {
            return "Remove sensitive or excluded wording from the extra lines."
        }
        if rows.contains(where:Profile.releaseLanguage) {
            return "Keep releases and dates in a source you can refresh."
        }
        return nil
    }
}

extension Meeting {
    public func continuation(at now:Date = Date()) -> [SupportingLine] {
        guard let answer = visible, answer.kind != .clarify, !answer.evidence.isEmpty else { return [] }
        let current = claims.filter { (-300...30*86400).contains(now.timeIntervalSince($0.citation.date)) }
        var seen = Set(answer.words.components(separatedBy:". ").map { $0.words.joined(separator:" ") })
        var lines = [SupportingLine]()
        if let profile, let cite = answer.evidence.first, cite.origin == .profile,
           cite.label == profile.workspace+" · Approved answer",
           profile.points.indices.contains(cite.line-1) {
            let point = profile.points[cite.line-1]
            guard point.enabled, profile.issue(with:point) == nil, point.detailIssue(in:profile) == nil else { return [] }
            let rows = (profile.length == .quick && point.response != cite.quote ? [point.response] : []) + point.detailLines
            for (index,row) in rows.enumerated() {
                guard let text = Safety.clean(row), !profile.blocks(text), !Profile.releaseLanguage(text),
                      seen.insert(text.words.joined(separator:" ")).inserted else { continue }
                let proof = Citation(origin:.profile,label:profile.workspace+" · Answer \(cite.line)",
                                     revision:Safety.digest(Data(text.utf8)),line:index+1,quote:text,date:profile.reviewed)
                let draft = Reply(words:text.sentence,kind:.answer,evidence:[proof],question:answer.question)
                guard Grounding.checked(draft,claims:current,name:name,now:now).kind == .answer else { continue }
                lines.append(SupportingLine(words:draft.words,source:proof))
            }
            return lines
        }
        let anchors = current.filter { answer.evidence.contains($0.citation) && $0.citation.author == nil }
        guard !anchors.isEmpty else { return [] }
        for candidate in current.sorted(by:{ $0.citation.date > $1.citation.date }) {
            guard lines.count < 3 else { break }
            guard !answer.evidence.contains(candidate.citation), candidate.citation.author == nil,
                  candidate.owner == .team || candidate.owner == .personal,
                  candidate.stage == .contribution || candidate.stage == .fact,
                  !Profile.releaseLanguage(candidate.spoken),
                  !answer.words.localizedCaseInsensitiveContains(candidate.spoken),
                  anchors.contains(where:{ Grounding.overlap(candidate,$0) }),
                  !current.contains(where:{ Grounding.incompatible(candidate,$0) }),
                  seen.insert(candidate.spoken.words.joined(separator:" ")).inserted else { continue }
            lines.append(SupportingLine(words:candidate.spoken,source:candidate.citation))
        }
        return lines
    }
}
