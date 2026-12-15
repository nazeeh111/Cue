import Foundation

extension Grounding {
    private static let negated = try! NSRegularExpression(
        pattern: #"(?i)^(.{1,64}?)\s+(?:did not|didn't|never|have not|haven't|has not|hasn't)\s+([a-z]+)\s+(.+)$"#)
    static let workActions = [
        "build":"built","develop":"developed","create":"created","test":"tested","design":"designed",
        "write":"wrote","implement":"implemented","review":"reviewed","merge":"merged","author":"authored",
        "prepare":"prepared","fix":"fixed","add":"added","lead":"led","own":"owned","complete":"completed",
        "integrate":"integrated","prototype":"prototyped","improve":"improved","reduce":"reduced",
        "increase":"increased","deliver":"delivered","document":"documented","maintain":"maintained"
    ]

    /// A negative statement can challenge existing attribution. It cannot be
    /// selected as proof of who did the work or that a release happened.
    static func deniedWork(_ text: String, source: Citation, name: String, correction: Bool) -> Claim? {
        guard !text.contains("?"), text.count <= 170,
              let match = negated.firstMatch(in:text,range:NSRange(text.startIndex...,in:text)),
              let who = Range(match.range(at:1),in:text),
              let verb = Range(match.range(at:2),in:text),
              let tail = Range(match.range(at:3),in:text) else { return nil }
        let actor = text[who].lowercased()
        let action = text[verb].lowercased()
        let irregular = ["written":"wrote"]
        guard let normalized = workActions[action] ?? irregular[action] ??
            (workActions.values.contains(action) ? action : nil) else { return nil }
        let owner: Ownership
        let canonical: String
        if (actor == "i" && (source.origin == .microphone || source.origin == .profile)) ||
            (!name.trimmed.isEmpty && actor == name.trimmed.lowercased()) {
            owner = .personal
            canonical = "i"
        } else if ["we","our team","the team","team"].contains(actor) {
            owner = .team
            canonical = "the team"
        } else if actor == "i" {
            owner = .other
            canonical = source.origin == .system ?
                (source.label == "Call" ? "a caller" : source.label.lowercased()) : "the author"
        } else {
            owner = .unknown
            canonical = actor
        }
        let terms = topics(String(text[tail]),name:name)
        guard !terms.isEmpty else { return nil }
        return Claim(owner:owner,stage:.deniedContribution,spoken:"Can we confirm who handled that work?",
            citation:source,topic:terms,corrects:correction,qualifiers:[],action:normalized,actor:canonical,object:terms)
    }

    static func deniesCredit(_ a: Claim, _ b: Claim) -> Bool {
        guard a.stage == .deniedContribution, b.stage == .contribution,
              a.action == b.action, a.actor == b.actor, !a.object.isEmpty, !b.object.isEmpty else { return false }
        return a.object.isSubset(of:b.object) || b.object.isSubset(of:a.object)
    }

    static func sameWork(_ original: Claim, _ replacement: Claim) -> Bool {
        guard original.owner == replacement.owner, original.actor == replacement.actor,
              overlap(original,replacement) else { return false }
        if status(original) || status(replacement) { return status(original) && status(replacement) }
        return original.action == replacement.action
    }

    /// Cards are allowed to choose wording, never to overrule current evidence.
    /// Compare the actual words that will be displayed, including a short version.
    static func checked(_ prepared: Reply, claims: [Claim], name: String, now: Date) -> Reply {
        guard prepared.kind == .answer, let source = prepared.evidence.first else { return prepared }
        let spoken = Citation(origin:source.origin,label:source.label,revision:source.revision,
                              line:source.line,quote:prepared.words,date:source.date)
        for proposed in parse(spoken,name:name) {
            if let other = claims.first(where:{ item in
                let age = now.timeIntervalSince(item.citation.date)
                return age >= -300 && age <= 30*86400 && incompatible(proposed,item)
            }) {
                let question = proposed.stage == .contribution || proposed.stage == .deniedContribution
                    ? "Can we confirm who owned that part of the work?"
                    : "Which of these details is current?"
                return Reply(words:question,kind:.clarify,evidence:[source,other.citation],question:prepared.question)
            }
        }
        return prepared
    }
}
