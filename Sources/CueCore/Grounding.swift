import Foundation

public enum Ownership: String, Sendable { case personal, team, other, unknown }
public enum Stage: String, Sendable { case contribution, deniedContribution, plan, shipped, withheld, fact, uncertain }
public enum Disposition: String, Sendable { case answer, correction, clarify }

public struct Reply: Sendable, Equatable {
    public let words: String
    public let kind: Disposition
    public let evidence: [Citation]
    public let question: String
    public var prior: [Citation] = []
    /// Current spoken clauses to emphasize. A citation can contain a preface
    /// such as “Correction” which should never change the display matching.
    public internal(set) var emphasis: [String] = []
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
    let actor: String
    let object: Set<String>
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
        "i","mine","an","a","test","tested","testing","review","reviewed","own","manage","prepare","document","lead","merge","add","fix","far","doing","lately","really","author","authored","recent","recently","pull","request","commits","hi","hey","quick","question","walk","us","through","share","bit","please","give","outline","explain","talk","describe","going","move","moved","can","target","targeting","schedule","scheduled","date","think","could","from","out",
        "many","currently","actually","latest","please","alright","okay","right","then","ships","shipping","deploys","releases","launches","eta","timing","never","ago","rollout","tomorrow","version","hasn","haven","didn","ve","ll","well","everyone","thanks","also","give","explain","progress","doing","next","last","week","month","up","went"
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
        var words = text.words
        guard !words.isEmpty else { return false }
        let wh: Set<String> = ["what","why","who","where","when","how","which"]
        // Discourse tags and greetings alone should not raise a response card.
        let joined = words.joined(separator:" ")
        let tags: Set<String> = ["you know","you see","isn t it","is that right","aren t they","right","all right",
                                 "yeah right","okay","ok","hello","hey","you know what","is it not"]
        if tags.contains(joined) { return false }
        if text.trimmed.hasSuffix("?") { return words.count > 1 || wh.contains(words[0]) }
        let lead: Set<String> = ["so","and","okay","hey","well","then","also","please","right","alright"]
        while let first = words.first, lead.contains(first) { words.removeFirst() }
        if words.starts(with:["quick","question"]) { words.removeFirst(2) }
        guard words.count > 1 else { return false }
        let first = words[0], second = words[1]
        // Transcribed replies and negative commands often start with an auxiliary.
        if ["do","did","have","has","is","was","are","will","should","would"].contains(first) && second == "not" { return false }
        if first == "will" && ["do","see","check","try","confirm"].contains(second) ||
            first == "can" && ["confirm","t"].contains(second) ||
            ["could","would","should","will"].contains(first) && second == "be" { return false }
        if first == "have" && ["a","an"].contains(second) || first == "tell" && second == "you" ||
            first == "was" && words.count == 2 && second == "that" { return false }
        if first == "what" && ["a","an"].contains(second) || first == "how" && ["good","nice","great"].contains(second) ||
            first == "when" && second == "the" || words.starts(with:["which","is","why"]) { return false }
        if first == "share" && ["an","a","your"].contains(second) ||
            first == "your" && ["experience","background","role","approach"].contains(second) ||
            first == "anything" && second == "else" { return true }
        if words.starts(with:["i","d","like","to","hear"]) || words.starts(with:["i","would","like","to","know"]) ||
            first == "you" && words.last == "right" && words.count > 4 { return true }
        if wh.contains(first) && ["we","i","they"].contains(second) && words.count > 3 { return false }
        if ["walk","talk","give"].contains(first) && ["me","us"].contains(second) { return true }
        return wh.contains(first) || ["did","does","do","can","could","will","would","have","has","are","is",
                                      "was","should","tell","explain","describe"].contains(first)
    }

    private static let clause = try! NSRegularExpression(
        pattern: #"(?i)^(?:(.+?)\s+)?((?:did not|didn't|won't|will not) (?:ship|deploy|release|launch)|(?:has not|hasn't|have not|haven't|never) (?:shipped|deployed|released|launched)|is not live|is on hold|blocked|paused|rolled back|cancelled|canceled|delayed|(?:only )?(?:plans? to|planned to|is planning to|are planning to|am planning to|aims? to|intends? to|expects? to|wants? to|will|might|may|would|could|should|is scheduled to|is planned for|is targeting|is due|targeting|is planned|is scheduled)|(?:(?<=we )|(?<=i )|(?<=they )|(?<=team ))(?:ship|release|deploy|launch|go live)|ships|releases|deploys|launches|goes live|shipped|released|went live|launched|deployed|is live|built|developed|created|tested|implemented|completed|fixed|designed|wrote|led|reviewed|merged|added|authored|integrated|owned|prepared|prototyped|improved|reduced|increased|delivered|documented|maintained|worked on|decided|agreed|approved|chose|costs|requires|is|are|was|has|uses|needs|owns)\b(.*)$"#)
    private static let contributions = Set("built developed created tested implemented completed fixed designed wrote led reviewed merged added authored integrated owned prepared prototyped improved reduced increased delivered documented maintained".words + ["worked on"])
    private static let shipped: Set<String> = ["shipped","released","went live","launched","deployed","is live"]
    private static let facts: Set<String> = ["decided","agreed","approved","chose","costs","requires","is","are","was","has","uses","needs","owns"]

    // A profile or the user's own microphone can supply biographical facts.
    // Preserve approved words. Topic aliases only help retrieve a line and
    // cannot give a fact the status of a completed action or release.
    private static func background(_ text: String, citation: Citation, name: String, correction: Bool) -> Claim? {
        guard citation.origin == .profile || citation.origin == .microphone, text.count < 155,
              !Profile.releaseLanguage(text), !text.contains("?"),
              !text.contains("·"), text.words.count > 2 else { return nil }
        let key = text.lowercased()
        guard key.hasPrefix("i "), ![" if "," unless "," maybe "," might "," would "," or "].contains(where:key.contains) else { return nil }
        let group: String
        let related: Set<String>
        if ["i use ","i work with ","i develop with ","i code in ","i build with "].contains(where:key.hasPrefix) {
            group = "tools"
            related = ["tools","tool","use","stack","tech","technologies","toolkit"]
        } else if ["i studied ","i graduated ","i trained at ","i earned a degree "].contains(where:key.hasPrefix) {
            group = "education"
            related = ["education","study","studied","school","background","training"]
        } else if key.hasPrefix("i have ") && (key.contains("experience") || key.contains("years")) ||
                    ["i worked in ","i worked at ","i worked with "].contains(where:key.hasPrefix) {
            group = "experience"
            related = ["experience","background"]
        } else if ["i work on ","i work in ","i focus on ","i specialize in ","i specialise in ","i manage ","i run ","i maintain "].contains(where:key.hasPrefix) {
            group = "focus"
            related = ["focus","working","specialize","specialise","specialty"]
        } else { return nil }
        let terms = topics(text,name:name)
        guard !terms.isEmpty else { return nil }
        let numbers = Set(text.words.filter { Int($0) != nil })
        return Claim(owner:.personal,stage:.fact,spoken:text.sentence,citation:citation,topic:terms.union(related),
                     corrects:correction,qualifiers:numbers,action:group,actor:"i",object:terms)
    }

    public static func parse(_ citation: Citation, name: String) -> [Claim] {
        guard let raw = Safety.clean(citation.quote) else { return [] }
        if let author = citation.author {
            guard author == .personal else { return [] }
            let title = raw.trimmingCharacters(in:CharacterSet(charactersIn:" ."))
            let terms = topics(title,name:name).union(["commit","change"])
            return [Claim(owner:.personal,stage:.contribution,spoken:"I authored the change “\(title)”.",
                          citation:citation,topic:terms,corrects:false,qualifiers:[],action:"authored",actor:"i",object:terms)]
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
            if citation.origin.isSpeech, correction, let denial = deniedDate(s) {
                return Claim(owner:.unknown,stage:.uncertain,spoken:"Can we check the date?",citation:citation,
                             topic:[],corrects:false,qualifiers:[denial],action:"date-denial",actor:"",object:[])
            }
            if let denial = deniedWork(s,source:citation,name:name,correction:correction) { return denial }
            if let bio = background(s,citation:citation,name:name,correction:correction) { return bio }
            guard !isQuestion(s), !s.contains("?"), s.count <= 170, s.count >= 4,
                  !s.lowercased().hasPrefix("if "), !s.lowercased().hasPrefix("maybe "),
                  let match = clause.firstMatch(in: s, range: NSRange(s.startIndex..., in:s)) else { return nil }
            func group(_ i: Int) -> String {
                Range(match.range(at: i), in: s).map { String(s[$0]).trimmed } ?? ""
            }
            var subject = group(1)
            let verb = group(2).lowercased(), tail = group(3)
            if ["have", "has"].contains(subject.words.last) { subject = subject.split(separator: " ").dropLast().joined(separator: " ") }
            // An adverb cannot turn a remote first-person claim into our own.
            var actorParts = subject.lowercased().split(separator:" ").map(String.init)
            while actorParts.count > 1, let last = actorParts.last,
                  ["personally","actually","already","recently","just","directly","also","finally"].contains(last) {
                actorParts.removeLast()
            }
            let actor = actorParts.joined(separator:" ")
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
                guard Set(actor.words).isDisjoint(with:["i","mine","my","myself","me","we","us","our","you","your","yourself"]) else { return nil }
                owner = .unknown
                who = subject.initialUpper
            }
            // Only assert personal work with an explicit subject. No imperative commit titles or speculative claims.
            guard !who.isEmpty, actor.split(separator: " ").count <= 7,
                  Set(actor.words).isDisjoint(with: ["if","unless","maybe","possibly","think","rumor","guess","said","believe","whether","never","not","might","probably","perhaps","could","should","would"]),
                  !tail.lowercased().hasPrefix("if "), !s.lowercased().contains(" unless "),
                  !s.lowercased().contains(" if "), !s.lowercased().contains(" or ") else { return nil }
            let stage: Stage
            let when = Set(tail.words)
            let present = ["ship","release","deploy","launch","go live","ships","releases","deploys","launches","goes live"].contains(verb)
            let later = !when.isDisjoint(with:["tomorrow","next","upcoming"])
            let earlier = !when.isDisjoint(with:["yesterday","ago","last"])
            let projected = present || ["will","might","could","may","is scheduled to","plans to","plan to"].contains(verb)
            let noProductionProof = !when.isDisjoint(with:["staging","sandbox","demo","localhost","preproduction","preview"]) ||
                tail.lowercased().contains("rolled back") || tail.lowercased().contains("rolled it back") ||
                tail.lowercased().contains("not in production")
            // Some recognizers drop the final sound in “the team shipped”.
            // The base form can warn of a conflict but never certify a date.
            let missingEnding = actor.words.last == "team" &&
                ["ship","release","deploy","launch","go live"].contains(verb)
            if missingEnding || shipped.contains(verb) && (later || noProductionProof) || projected && earlier ||
               present && when.isDisjoint(with:dates) && !later && !when.contains("today") {
                // Preserve every word. An inconsistent tense can be a recognition error.
                stage = .uncertain
            } else if shipped.contains(verb) { stage = .shipped }
            else if contributions.contains(verb) { stage = .contribution }
            else if facts.contains(verb) { stage = .fact }
            else if verb.hasPrefix("never ") || verb.contains("not ") || verb.contains("n't ") || ["blocked","paused","delayed","rolled back","cancelled","canceled","is on hold"].contains(verb) { stage = .withheld }
            else { stage = .plan }
            if stage == .fact && ["i","we","the team"].contains(actor) && ["is","are","was","has"].contains(verb) { return nil }
            let action: String
            switch (owner,verb) {
            case (.personal,"plans to"): action = "plan to"
            case (.personal,"is planning to"): action = "am planning to"
            case (.team,"plan to"),(.other,"plan to"): action = "plans to"
            case (.team,"ship"),(.team,"release"),(.team,"deploy"),(.team,"launch"): action = verb + (verb == "launch" ? "es" : "s")
            case (.team,"go live"): action = "goes live"
            case (.team,"are planning to"),(.other,"am planning to"): action = "is planning to"
            case (.team,_) where verb.hasPrefix("haven't "): action = "hasn't " + verb.dropFirst(8)
            case (.team,_) where verb.hasPrefix("have not "): action = "has not " + verb.dropFirst(9)
            case (.personal,_) where verb.hasPrefix("hasn't "): action = "haven't " + verb.dropFirst(7)
            case (.personal,_) where verb.hasPrefix("has not "): action = "have not " + verb.dropFirst(8)
            default: action = verb
            }
            let phrase = "\(who) \(action) \(tail)".trimmed.sentence
            guard phrase.count <= 155 else { return nil }
            var topic = topics(phrase, name: name)
            guard !topic.isEmpty else { return nil }
            // ASR can inflect an object after an already inconsistent tense.
            // Expand only the warning. A stem can never license an assertion.
            if stage == .uncertain && citation.origin.isSpeech {
                let stems = topic.filter { $0.count >= 6 && $0.hasSuffix("ed") }.flatMap {
                    [String($0.dropLast(2)),String($0.dropLast())]
                }
                topic.formUnion(stems)
            }
            let qualifiers = Set(phrase.words.filter { dates.contains($0) || Int($0) != nil })
            return Claim(owner:owner, stage:stage, spoken:phrase, citation:citation, topic:topic,
                         corrects:correction && stage != .uncertain, qualifiers:qualifiers, action:action,
                         actor:who.lowercased(),object:topics(tail,name:name))
        }
    }

    private static func deniedDate(_ text: String) -> String? {
        let words = text.words
        guard words.count <= 7, Set(words).isSubset(of:dates.union(["on","not","instead","of"])),
              let index = words.firstIndex(of:"not") else { return nil }
        return words.dropFirst(index+1).first(where:dates.contains)
    }

    static func denial(of claim: Claim, in claims: [Claim], now: Date) -> Claim? {
        guard status(claim), !claim.qualifiers.isEmpty else { return nil }
        return claims.first { item in
            let age = now.timeIntervalSince(item.citation.date)
            return item.action == "date-denial" && age >= 0 && age <= 30*86400 &&
                item.citation.date >= claim.citation.date && !item.qualifiers.isDisjoint(with:claim.qualifiers)
        }
    }

    static func overlap(_ a: Claim, _ b: Claim) -> Bool {
        return !a.topic.isEmpty && (a.topic.isSubset(of: b.topic) || b.topic.isSubset(of: a.topic))
    }

    static func status(_ c: Claim) -> Bool { [.shipped,.withheld,.plan,.uncertain].contains(c.stage) }

    static func incompatible(_ a: Claim, _ b: Claim) -> Bool {
        if a.stage == .deniedContribution || b.stage == .deniedContribution {
            return deniesCredit(a,b) || deniesCredit(b,a)
        }
        if a.stage == b.stage && a.action == b.action {
            if a.stage == .contribution && !a.object.isEmpty && a.object == b.object && a.actor != b.actor {
                return true
            }
            if a.stage == .fact && a.actor == b.actor && a.object != b.object &&
                ["is","are","was","costs"].contains(a.action) { return true }
        }
        guard overlap(a,b) else { return false }
        if status(a) && status(b) {
            if a.stage == .uncertain || b.stage == .uncertain { return true }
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
                               preferred: String? = nil, context: Set<String> = []) -> Reply {
        func clarify(_ text: String, _ proof: [Citation] = []) -> Reply {
            Reply(words: text,kind:.clarify,evidence:proof,question:question)
        }
        let explicit = topics(question, name:name)
        let asked = explicit.isEmpty ? context : explicit
        let words = Set(question.words)
        let team = words.contains("team") || words.contains("we") && words.isDisjoint(with:["i","my","you","your"])
        let personal = !words.isDisjoint(with: ["i","you","personally","my","mine","contribution"]) || (!team && words.contains("your")) ||
            !words.isDisjoint(with: Set(name.words))
        let wantsStatus = !words.isDisjoint(with: ["shipped","ship","release","released","live","production","deploy","launch","status","plan","planned","when","out","progress","update","eta","timing","rollout","shipping","ships"])
        var verbs = workActions
        verbs["commit"] = "authored"
        let requested = Set(words.compactMap { verbs[$0] ?? (contributions.contains($0) ? $0 : nil) })
        if asked.isEmpty && words.count == 1 && !words.isDisjoint(with:["what","who","why","where","when","how","which"]) {
            return clarify("Which part would you like me to clarify?")
        }
        let usable = claims.filter { c in
            c.stage != .deniedContribution && c.action != "date-denial" && (asked.isEmpty || asked.isSubset(of:c.topic))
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
        let exactRelease = !words.isDisjoint(with: ["ship","shipped","release","released","production","live","deploy","launch"])
        let progress = ranked.first(where: { item in
            let deliveryPlan = item.stage != .plan ||
                !Set(item.spoken.words).isDisjoint(with:["ship","ships","release","releases","deploy","deploys","live","rollout","launch","launches","production"])
            return status(item) && (!exactRelease || deliveryPlan) && (!team || item.owner == .team)
                && (team || !personal || item.owner == .personal)
        })
        if asked.isEmpty && wantsStatus && !words.isDisjoint(with:["it","this","that","them","those"]) &&
            progress != nil, let first = progress, let different = fresh.first(where:{ status($0) && !overlap(first,$0) }) {
            return clarify("Which release are we talking about?",[first.citation,different.citation])
        }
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
        if wantsStatus && progress == nil && exactRelease {
            return clarify("Do we have a release confirmation, or is this still work in progress?",[chosen[0].citation])
        }
        for selected in chosen {
            if let denial = claims.first(where:{ item in
                let age = now.timeIntervalSince(item.citation.date)
                return age >= -300 && age <= 30*86400 && deniesCredit(item,selected)
            }) {
                return clarify("Can we confirm who owned that part of the work?",[selected.citation,denial.citation])
            }
            if let denied = denial(of:selected,in:claims,now:now) {
                return clarify("Can we confirm the corrected date before I use it?",[selected.citation,denied.citation])
            }
            let conflict = fresh.first { selected != $0 && incompatible(selected,$0) }
            if selected.stage == .uncertain || conflict?.stage == .uncertain {
                let proof = [selected.citation] + (conflict.map { [$0.citation] } ?? [])
                return clarify("Can we confirm what’s live in production and what’s still planned?", proof)
            }
            if let conflict {
                let prompt: String
                if [selected.stage,conflict.stage].contains(.shipped) && selected.stage != conflict.stage {
                    prompt = "Can we confirm whether this is live or still planned?"
                } else if selected.actor != conflict.actor && selected.stage == .contribution {
                    prompt = "Can we confirm who owned that part of the work?"
                } else { prompt = "Which of these updates is current? I want to confirm before I answer." }
                return clarify(prompt, [selected.citation,conflict.citation])
            }
        }
        if words.contains("why") && !chosen.contains(where:{ item in
            let phrase = item.spoken.lowercased()
            return ["because ","due to ","so that ","in order to "].contains(where:phrase.contains)
        }) {
            return clarify("Can we check the reason for that decision?",chosen.map(\.citation))
        }
        if words.contains("how") && !requested.isEmpty && !chosen.contains(where:{
            !Set($0.spoken.words).isDisjoint(with:["using","with","by","through","via"])
        }) {
            return clarify("Which part of the process would be useful to go through?",chosen.map(\.citation))
        }
        if chosen.count == 2 && chosen[0].spoken.count + chosen[1].spoken.count > 182 {
            return clarify("Can we take my contribution and the release status one at a time?", chosen.map(\.citation))
        }
        return Reply(words:chosen.map(\.spoken).joined(separator:" "),kind:.answer,
                     evidence:chosen.map(\.citation),question:question)
    }
}
