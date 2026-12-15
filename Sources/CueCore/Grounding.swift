import Foundation

public enum Ownership: String, Sendable { case personal, team, other, unknown }
public enum Stage: String, Sendable { case contribution, plan, shipped, withheld, fact }
public enum Disposition: String, Sendable { case answer, correction, clarify }

public struct Reply: Sendable, Equatable {
    public let words: String
    public let kind: Disposition
    public let evidence: [Citation]
    public let question: String
    public var prior: [Citation] = []
    public var signature: String { words.words.joined(separator: " ") }
    public var header: String {
        switch kind {
        case .answer: "Say this"
        case .correction: "Correction"
        case .clarify: "Ask to confirm"
        }
    }
}

public struct Claim: Equatable, Sendable {
    public let owner: Ownership
    public let stage: Stage
    public let spoken: String
    public let citation: Citation
    public let topic: Set<String>
    public let corrects: Bool
    let qualifiers: Set<String>
    let action: String
}

public enum Grounding {
    private static let filler: Set<String> = [
        "did","this","about","for","us","is","it","in","of","a","an","the","to","and","or","on","with","by","at",
        "was","were","been","are","you","your","i","our","my","me","we","he","she","they","now","going","that",
        "do","does","done","have","has","could","can","should","would","will","just","actually","what","when","who",
        "where","why","which","how","whether","there","tell","please","give","status","update","today","yet","already",
        "personally","contribution","part","work","worked","finish","finished","build","built","shipped","ship","plan",
        "planning","planned","plans","release","released","team","own","owned","implement","implemented","design",
        "designed","deliver","delivered","complete","completed","change","changes","changed","contribute","contributed",
        "still","only","go","live","deploy","deployed","launch","launched","ready","result","results","correction",
        "latest","so","any","really","not","don","t","s","please","production","made","make","write","wrote",
        "i","mine","an","a","test","tested","testing","review","reviewed","own","manage","prepare","document","lead","merge","add","fix","far","doing","lately","really","author","authored","recent","recently","pull","request","commits","going","move","moved","can","target","targeting","schedule","scheduled","date","think","could","from","out",
        "well","everyone","thanks","also","give","explain","progress","doing","next","last","week","month","up","went"
    ]
    private static let dates: Set<String> = [
        "monday","tuesday","wednesday","thursday","friday","saturday","sunday","tomorrow","tonight","yesterday",
        "january","february","march","april","may","june","july","august","september","october","november","december"
    ]
    static func topics(_ text: String, name: String) -> Set<String> {
        let omit = filler.union(name.words).union(dates)
        return Set(text.words.filter { !omit.contains($0) && $0.count > 1 && Int($0) == nil })
    }

    public static func isQuestion(_ text: String) -> Bool {
        let words = text.words
        guard words.count > 1 else { return false }
        if text.hasSuffix("?") { return true }
        let interrogatives = ["what","why","who","where","when","how","which","did","does","do","can","could","will",
                              "would","have","has","are","is","was","should","tell","explain"]
        return interrogatives.contains(words[0]) ||
            (words.count > 2 && ["so","and","okay","hey","well","then","also"].contains(words[0]) && interrogatives.contains(words[1]))
    }

    private static let clause = try! NSRegularExpression(
        pattern: #"(?i)^(?:(.+?)\s+)?(did not (?:ship|deploy|release)|didn't (?:ship|deploy|release)|has not (?:shipped|deployed|released)|hasn't (?:shipped|deployed|released)|haven't (?:shipped|deployed|released)|won't (?:ship|deploy|release)|is not live|is on hold|blocked|paused|rolled back|cancelled|canceled|delayed|(?:only )?(?:plans? to|planned to|is planning to|are planning to|am planning to|aims? to|intends? to|expects? to|wants? to|will|might|may|would|could|should|is scheduled to|is planned for|is targeting|is due|targeting|is planned|is scheduled)|shipped|released|went live|launched|deployed|is live|built|developed|created|tested|implemented|completed|fixed|designed|wrote|led|reviewed|merged|added|authored|integrated|owned|prepared|prototyped|improved|reduced|increased|delivered|documented|maintained|worked on|decided|agreed|approved|chose|costs|requires|is|are|was|has|uses|needs|owns)\b(.*)$"#)
    private static let contributions = Set("built developed created tested implemented completed fixed designed wrote led reviewed merged added authored integrated owned prepared prototyped improved reduced increased delivered documented maintained".words + ["worked on"])
    private static let shipped: Set<String> = ["shipped","released","went live","launched","deployed","is live"]
    private static let facts: Set<String> = ["decided","agreed","approved","chose","costs","requires","is","are","was","has","uses","needs","owns"]

    public static func parse(_ citation: Citation, name: String) -> [Claim] {
        guard let raw = Safety.clean(citation.quote) else { return [] }
        if let author = citation.author {
            guard author == .personal else { return [] }
            let title = raw.trimmingCharacters(in:CharacterSet(charactersIn:" ."))
            let terms = topics(title,name:name).union(["commit","change"])
            return [Claim(owner:.personal,stage:.contribution,spoken:"I authored the change “\(title)”.",
                          citation:citation,topic:terms,corrects:false,qualifiers:[],action:"authored")]
        }
        let normalized = raw.replacingOccurrences(of:"’",with:"'").replacingOccurrences(of:"‘",with:"'")
            .replacingOccurrences(of:#"(?i)^correction\.\s+"#,with:"Correction, ",options:.regularExpression)
            .replacingOccurrences(of:#"(?i)\b(we|i|they)'ve\s+"#,with:"$1 ",options:.regularExpression)
            .replacingOccurrences(of:#"(?i)\b(?:have|has) (?:already )?(?=released|deployed|launched|built|shipped|designed|delivered|implemented|reviewed|tested|worked|written|fixed)"#,with:"",options:.regularExpression)
        let fragments = normalized.replacingOccurrences(of: #"(?i)[,;]?\s+(?:but|and)\s+(?=(?:the team|we|i)\s)"#,
                                                with: ". ", options: .regularExpression)
            .components(separatedBy: ". ")
        return fragments.prefix(6).compactMap { part in
            var s = part.trimmingCharacters(in: CharacterSet(charactersIn:" -*•\t.!"))
            let before = s
            s = s.replacingOccurrences(of: #"(?i)^(?:correction|actually|update|sorry|to correct that|i meant|let me correct that)[,:. -]+\s*"#, with: "", options: .regularExpression)
            let correction = s != before
            guard !s.hasPrefix("["), !s.lowercased().hasPrefix("draft ") else { return nil }
            guard !isQuestion(s), !s.contains("?"), s.count <= 170, s.count >= 4,
                  !s.lowercased().hasPrefix("if "), !s.lowercased().hasPrefix("maybe "),
                  let match = clause.firstMatch(in: s, range: NSRange(s.startIndex..., in:s)) else { return nil }
            func group(_ i: Int) -> String {
                Range(match.range(at: i), in: s).map { String(s[$0]).trimmed } ?? ""
            }
            var subject = group(1)
            let verb = group(2).lowercased(), tail = group(3)
            if ["have", "has"].contains(subject.words.last) { subject = subject.split(separator: " ").dropLast().joined(separator: " ") }
            let actor = subject.lowercased()
            let owner: Ownership
            let who: String
            if actor == "i" && (citation.origin == .microphone || citation.origin == .profile) || (!name.trimmed.isEmpty && actor == name.trimmed.lowercased()) {
                owner = .personal
                who = "I"
            } else if ["we","our team","the team","team"].contains(actor) {
                owner = .team
                who = "The team"
            } else if actor == "i" {
                owner = .other
                who = citation.origin == .system ? (citation.label == "Call" ? "A caller" : citation.label) : "The author"
            } else {
                owner = .unknown
                who = subject.initialUpper
            }
            // Only assert personal work with an explicit subject. No imperative commit titles or speculative claims.
            guard !who.isEmpty, actor.split(separator: " ").count <= 7,
                  Set(actor.words).isDisjoint(with: ["if","unless","maybe","possibly","think","rumor","guess","said","believe","whether","never","not","might","probably","perhaps","could","should","would"]),
                  !tail.lowercased().hasPrefix("if "), !s.lowercased().contains(" unless "),
                  !s.lowercased().contains(" if "), !s.lowercased().contains(" or ") else { return nil }
            let stage: Stage
            if shipped.contains(verb) { stage = .shipped }
            else if contributions.contains(verb) { stage = .contribution }
            else if facts.contains(verb) { stage = .fact }
            else if verb.contains("not ") || verb.contains("n't ") || ["blocked","paused","delayed","rolled back","cancelled","canceled","is on hold"].contains(verb) { stage = .withheld }
            else { stage = .plan }
            if stage == .fact && ["i","we","the team"].contains(actor) && ["is","are","was","has"].contains(verb) { return nil }
            let action: String
            switch (owner,verb) {
            case (.personal,"plans to"): action = "plan to"
            case (.personal,"is planning to"): action = "am planning to"
            case (.team,"plan to"),(.other,"plan to"): action = "plans to"
            case (.team,"are planning to"),(.other,"am planning to"): action = "is planning to"
            case (.team,"haven't shipped"): action = "hasn't shipped"
            default: action = verb
            }
            let phrase = "\(who) \(action) \(tail)".trimmed.sentence
            guard phrase.count <= 155 else { return nil }
            let topic = topics(phrase, name: name)
            guard !topic.isEmpty else { return nil }
            let qualifiers = Set(phrase.words.filter { dates.contains($0) || Int($0) != nil })
            return Claim(owner:owner, stage:stage, spoken:phrase, citation:citation, topic:topic,
                         corrects:correction, qualifiers:qualifiers, action:action)
        }
    }

    static func overlap(_ a: Claim, _ b: Claim) -> Bool {
        return !a.topic.isEmpty && (a.topic.isSubset(of: b.topic) || b.topic.isSubset(of: a.topic))
    }

    static func status(_ c: Claim) -> Bool { [.shipped,.withheld,.plan].contains(c.stage) }

    static func incompatible(_ a: Claim, _ b: Claim) -> Bool {
        guard overlap(a,b) else { return false }
        if status(a) && status(b) {
            if (a.stage == .shipped) != (b.stage == .shipped) { return true }
            if a.stage == .plan && b.stage == .withheld { return true }
            if b.stage == .plan && a.stage == .withheld { return true }
        } else if a.stage != b.stage || a.action != b.action { return false }
        if a.stage == .contribution && a.owner != b.owner && a.topic == b.topic { return true }
        if !a.qualifiers.isEmpty && !b.qualifiers.isEmpty && a.qualifiers != b.qualifiers { return true }
        if a.stage == .fact && a.spoken.lowercased() != b.spoken.lowercased() && a.topic != b.topic {
            return a.spoken.words.first == b.spoken.words.first
        }
        return false
    }

    public static func resolve(question: String, claims: [Claim], name: String, now: Date = Date(),
                               preferred: String? = nil) -> Reply {
        func clarify(_ text: String, _ proof: [Citation] = []) -> Reply {
            Reply(words: text,kind:.clarify,evidence:proof,question:question)
        }
        let asked = topics(question, name:name)
        let words = Set(question.words)
        let team = words.contains("team")
        let personal = !words.isDisjoint(with: ["i","you","personally","my","mine","contribution"]) || (!team && words.contains("your")) ||
            !words.isDisjoint(with: Set(name.words))
        let wantsStatus = !words.isDisjoint(with: ["shipped","ship","release","released","live","production","deploy","launch","status","plan","planned","when","out","progress","update"])
        let verbs = ["build":"built","test":"tested","design":"designed","write":"wrote","implement":"implemented",
                     "review":"reviewed","merge":"merged","author":"authored","commit":"authored","prepare":"prepared","fix":"fixed","add":"added","lead":"led","own":"owned"]
        let requested = Set(words.compactMap { verbs[$0] ?? (contributions.contains($0) ? $0 : nil) })
        let usable = claims.filter { c in
            asked.isEmpty || asked.isSubset(of:c.topic)
        }
        let fresh = usable.filter {
            let age = now.timeIntervalSince($0.citation.date)
            return age >= -300 && age <= 30 * 86400
        }
        guard !fresh.isEmpty else {
            if let old = usable.first { return clarify("Is there a recent update we can check before I confirm that?",[old.citation]) }
            return clarify("Which decision or change should I check before I confirm that?")
        }
        func score(_ c: Claim) -> Int {
            c.topic.intersection(asked).count * 10 + (personal && c.owner == .personal ? 4 : 0)
                + (wantsStatus && status(c) ? 4 : 0) + (c.citation.id == preferred ? 2 : 0)
        }
        let ranked = fresh.sorted { a,b in
            let x = score(a), y = score(b)
            return x == y ? a.citation.date > b.citation.date : x > y
        }
        let matchesAction: (Claim) -> Bool = { requested.isEmpty || requested.contains($0.action) }
        let mine = ranked.first(where: { $0.owner == .personal && matchesAction($0) && (team || !wantsStatus || status($0)) })
        let progress = ranked.first(where: { status($0) && (!team || $0.owner == .team) && (team || !personal || $0.owner == .personal) })
        if !requested.isEmpty && !ranked.contains(where:matchesAction) {
            return clarify("Can we confirm who handled that part of the work?", [ranked[0].citation])
        }
        if personal && mine == nil && !wantsStatus {
            return clarify("Can we confirm which part I owned and which part the team handled?", [ranked[0].citation])
        }
        var chosen = [Claim]()
        if personal, let mine { chosen.append(mine) }
        if wantsStatus, let progress, !chosen.contains(progress) { chosen.append(progress) }
        if team && wantsStatus && progress == nil {
            return clarify("Can we confirm what the team has actually released?", [ranked[0].citation])
        }
        if chosen.isEmpty {
            guard let first = ranked.first(where: { matchesAction($0) && (!team || $0.owner == .team) }) else {
                return clarify("Which part did the team handle?", [ranked[0].citation])
            }
            chosen = [first]
        }
        if personal && wantsStatus && mine == nil {
            return clarify("I can see the team update. Can we confirm which part was mine?", [chosen[0].citation])
        }
        if wantsStatus && progress == nil && !words.isDisjoint(with: ["ship","shipped","release","released","production","live","deploy","launch"]) {
            return clarify("Do we have a release confirmation, or is this still work in progress?",[chosen[0].citation])
        }
        for selected in chosen {
            if let conflict = fresh.first(where: { incompatible(selected,$0) }) {
                let prompt: String
                if [selected.stage,conflict.stage].contains(.shipped) && selected.stage != conflict.stage {
                    prompt = "Can we confirm whether this is live or still planned?"
                } else if selected.owner != conflict.owner && selected.stage == .contribution {
                    prompt = "Can we confirm who owned that part of the work?"
                } else { prompt = "Which of these updates is current? I want to confirm before I answer." }
                return clarify(prompt, [selected.citation,conflict.citation])
            }
        }
        if chosen.count == 2 && chosen[0].spoken.count + chosen[1].spoken.count > 182 {
            return clarify("Can we take my contribution and the release status one at a time?", chosen.map(\.citation))
        }
        return Reply(words:chosen.map(\.spoken).joined(separator:" "),kind:.answer,
                     evidence:chosen.map(\.citation),question:question)
    }
}
