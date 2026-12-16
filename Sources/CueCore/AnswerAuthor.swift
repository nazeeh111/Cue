import Foundation

extension Profile {
    /// A preview can open an existing answer or start a draft. Only the user
    /// can supply the answer. Never copy material from a meeting or a provider.
    public func canPrepare(_ input: String) -> Bool {
        guard let safe = Safety.clean(input), safe.count <= 350, !safe.contains("|"),
              !blocks(safe), !blocks(expand(safe)),
              !Self.releaseLanguage(expand(safe)) else { return false }
        return !expand(safe).words.contains("team")
    }

    public func exactPoint(for input: String) -> TalkingPoint? {
        let prompt = canonical(expand(input))
        guard !prompt.isEmpty else { return nil }
        return points.first { item in
            item.question.components(separatedBy:"|").contains { canonical(expand($0.trimmed)) == prompt }
        }
    }

    public func matchingPoints(_ phrase: String) -> Set<UUID> {
        let query = canonical(phrase)
        return Set(points.compactMap { point in
            guard !query.isEmpty else { return point.id }
            let text = [point.question,point.response,point.short,point.detail ?? ""].joined(separator:" ")
            return canonical(text).contains(query) ? point.id : nil
        })
    }

    public func issue(with point: TalkingPoint) -> String? {
        if point.question.trimmed.isEmpty { return "Add the question the other person might ask." }
        if point.response.trimmed.isEmpty { return "Add a reply in your own words." }
        if point.response.count > 178 { return "Shorten your reply by \(point.response.count-178) characters." }
        if point.short.count > 110 { return "Shorten the one-line reply by \(point.short.count-110) characters." }
        if point.question.count > 350 { return "Keep all question variants within 350 characters." }
        let values = [point.question,point.response,point.short].filter { !$0.trimmed.isEmpty }
        if values.contains(where:{ Safety.clean($0) == nil }) { return "Remove sensitive text before using this answer." }
        if values.contains(where:blocks) { return "This answer matches a private topic in Boundaries." }
        if Self.releaseLanguage(point.response) || Self.releaseLanguage(point.short) {
            return "For release dates and status, attach a current source instead."
        }
        if let issue = point.detailIssue(in:self) { return issue }
        let prompts = point.question.components(separatedBy:"|")
        if !prompts.contains(where:canPrepare) { return "Use an individual question. Team and release updates need supporting facts." }
        return nil
    }
}
