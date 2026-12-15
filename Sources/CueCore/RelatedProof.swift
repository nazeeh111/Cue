import Foundation

extension Meeting {
    /// Skip the provider entirely unless it can choose additional proof.
    /// Never use an unrelated turn to fill a prompt or send a private alias.
    public func rankingSelection(at now: Date = Date()) -> Selection? {
        guard !holding, pending == nil, let reply = visible, reply.kind == .answer,
              !reply.evidence.isEmpty, reply.evidence.allSatisfy({ $0.origin != .profile && $0.origin != .screen }),
              (profile?.expand(reply.question) ?? reply.question) == reply.question else { return nil }
        let current = claims.filter { item in
            let age = now.timeIntervalSince(item.citation.date)
            return age >= -300 && age <= 30*86400 && item.stage != .uncertain && item.stage != .deniedContribution &&
                item.citation.origin != .profile && item.citation.origin != .screen
        }
        let anchors = current.filter { reply.evidence.contains($0.citation) }
        guard !anchors.isEmpty else { return nil }
        var selected = reply.evidence
        var seen = Set(selected.map(\.id))
        for item in current.sorted(by:{ $0.citation.date > $1.citation.date }) {
            guard selected.count < 6 else { break }
            guard anchors.contains(where:{ anchor in
                anchor.citation.origin == item.citation.origin && Grounding.overlap(anchor,item) &&
                    !Grounding.incompatible(item,anchor)
            }), seen.insert(item.citation.id).inserted else { continue }
            selected.append(item.citation)
        }
        guard selected.count > reply.evidence.count else { return nil }
        return try? Selection(question:reply.question,evidence:selected)
    }
}
