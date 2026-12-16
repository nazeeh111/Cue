import Foundation

/// Holds a rolling, memory-only transcript and one pinned suggestion. All entry points
/// take an explicit date so that timing, expiry and correction tests need no sleeps.
public struct Meeting {
    public var name: String
    public var automatic = true
    public var retention: TimeInterval = 1800
    public var readingTime: TimeInterval = 4
    private var readingInterval: TimeInterval { min(30,max(1,readingTime)) }
    private var selectedPrompt: UUID?

    /// The person saw the proposed wording and explicitly chose to use it.
    @discardableResult public mutating func useMatch(_ match: PromptMatch, choice: Citation, at now: Date = Date()) -> Bool {
        guard let replacement = matchedAnswer(match,choice:choice,at:now),
              let i = match.input.evidence.firstIndex(of:choice), now.timeIntervalSince(askedAt) < min(90,retention) else { return false }
        selectedPrompt = match.ids[i]
        reply = replacement
        generation &+= 1
        changes += 1
        nextUpdate = now.addingTimeInterval(readingInterval)
        return true
    }

    private var subject = Set<String>()
    public private(set) var paused = false
    public private(set) var hidden = false
    public private(set) var turns = [Turn]()
    public private(set) var documents = [String:Document]()
    public private(set) var partials = [Origin:String]()
    public private(set) var question: String?
    public private(set) var reply: Reply?
    public private(set) var generation: UInt64 = 0
    public private(set) var interruptions = 0
    public private(set) var suppressed = 0
    public private(set) var filtered = 0
    public private(set) var changes = 0
    public private(set) var holding = false
    public private(set) var pending: String?
    private var nextUpdate = Date.distantPast
    private var mode = QuickAction.answer
    private var askedAt = Date.distantPast
    private var pendingAt = Date.distantPast
    private var remoteFirstPerson = false
    private var pendingRemote = false
    private var partialDates = [Origin:Date]()
    private var removedAt = Set<String>()
    // Keep the last verified timestamp through a read failure. Content,
    // including superseded proof, is invalidated immediately.
    private var verifiedAt = [String:Date]()
    private var turnDates = [String:Date]()
    // Keep only hashes of manually discarded IDs, never their text.
    private var discarded = Set<String>()
    public private(set) var profile: Profile?
    private var personal = [Claim]()
    private var spoken = [Claim]()
    private var written = [String:[Claim]]()
    private var dismissed = ""
    private var dismissedAt = Date.distantPast
    public var visible: Reply? { paused || hidden ? nil : reply }
    public var claims: [Claim] { spoken + personal + written.keys.sorted().flatMap { written[$0] ?? [] } }

    public init(name: String = "Nazeeh") { self.name = name }

    public mutating func apply(_ identity: Profile?) {
        // Crossing workspaces always drops previous working state.
        let prior = generation
        let options = (hidden,automatic,retention,readingTime)
        self = Meeting(name:identity?.name ?? "Nazeeh")
        (hidden,automatic,retention,readingTime) = options
        generation = prior &+ 1
        profile = identity
        personal = identity?.statements.flatMap { Grounding.parse($0,name:name) } ?? []
    }
    private func resolve(_ question: String,at date: Date,preferred: String? = nil) -> Reply {
        if remoteFirstPerson {
            return Reply(words:"Can we clarify whose contribution we’re discussing?",kind:.clarify,evidence:[],question:question)
        }
        if mode != .answer { return Grounding.assist(mode,turns:turns,claims:claims,now:date) }
        let prompt = profile?.expand(question) ?? question
        let answer = Grounding.resolve(question:prompt,claims:claims,name:name,now:date,preferred:preferred,context:subject)
        let local = Reply(words:answer.words,kind:answer.kind,evidence:answer.evidence,question:question)
        if let id = selectedPrompt, let profile,
           let point = profile.points.first(where:{ $0.id == id && $0.enabled }),
           let trigger = point.question.components(separatedBy:"|").first,
           let saved = profile.personalReply(to:trigger), saved.kind == .answer,
           local.kind == .clarify, local.evidence.isEmpty {
            let candidate = Reply(words:saved.words,kind:.answer,evidence:saved.evidence,question:question)
            return Grounding.checked(candidate,claims:claims,name:name,now:date)
        }
        if let approved = profile?.personalReply(to:question) {
            let conflict = local.kind == .clarify && local.evidence.count >= 2
            if !conflict { return Grounding.checked(approved,claims:claims,name:name,now:date) }
        }
        guard let profile, local.kind == .answer else { return local }
        let reversed = profile.order == .team && local.evidence.count == 2
        var words = local.words
        var proof = local.evidence
        if reversed {
            let pair = local.words.components(separatedBy:". ")
            if pair.count == 2 {
                words = pair.reversed().map(\.sentence).joined(separator:" ")
                proof.reverse()
            }
        }
        return Reply(words:words,kind:local.kind,evidence:proof,question:question)
    }
    public mutating func hide(_ value: Bool) { hidden = value; holding = false; generation &+= 1 }
    public mutating func hold(_ value: Bool) { holding = value }
    public mutating func pause() {
        paused = true
        partials.removeAll()
        partialDates.removeAll()
        dismiss()
    }
    public mutating func resume() { paused = false; generation &+= 1 }
    public mutating func dismiss(at date: Date = Date()) {
        selectedPrompt = nil
        mode = .answer
        dismissed = question?.words.joined(separator:" ") ?? ""
        dismissedAt = date
        reply = nil
        subject.removeAll()
        question = nil
        pending = nil
        holding = false
        nextUpdate = .distantPast
        generation &+= 1
    }
    public mutating func erase() {
        let old = generation
        let config = (automatic,retention,hidden,readingTime)
        self = Meeting(name:name)
        (automatic,retention,hidden,readingTime) = config
        generation = old &+ 1
        paused = true
    }

    public mutating func tick(at date: Date = Date()) {
        if date.timeIntervalSince(pendingAt) >= min(90,retention) { pending = nil }
        for (channel,updated) in partialDates where date.timeIntervalSince(updated) >= min(10,retention) {
            partials[channel] = nil
            partialDates[channel] = nil
        }
        // Each snapshot expires on its own clock. Historical proof must not extend it.
        for doc in documents.values where doc.origin == .screen && date.timeIntervalSince(doc.date) >= 60 {
            forget(doc.key,at:date)
        }
        let savedPending = pending
        let expired = Set(turnDates.compactMap { date.timeIntervalSince($0.value) >= retention ? $0.key : nil })
        if !expired.isEmpty {
            generation &+= 1
            expired.forEach { turnDates[$0] = nil }
            spoken.removeAll { expired.contains($0.citation.revision) }
            turns.removeAll { expired.contains($0.id) }
            markOverlaps(keepTotal:true)
            if let r = reply, (r.evidence + r.prior).contains(where:{ expired.contains($0.revision) }) { dismiss(at:date) }
        }
        if date.timeIntervalSince(askedAt) >= min(retention,90) && question != nil { dismiss(at:date) }
        if pending == nil && !paused { pending = savedPending }
        if !holding && !paused && date >= nextUpdate, let latest = pending {
            pending = nil
            ask(latest,at:date,force:true,remote:pendingRemote)
        }
    }

    /// Replacing a document removes all superseded claims, including deleted lines.
    @discardableResult public mutating func replace(_ source: Document, at date: Date = Date()) -> Bool {
        if !removedAt.isEmpty && removedAt.contains(Safety.digest(Data(source.key.utf8))) { return false }
        if let latest = verifiedAt[source.key], source.date < latest { return false }
        if let prior = documents[source.key] {
            guard source.date >= prior.date, source.revision != prior.revision || source.date != prior.date else { return false }
        }
        let clean = profile.map { source.excluding($0) } ?? source
        verifiedAt[source.key] = source.date
        documents[source.key] = clean
        written[source.key] = clean.citations.flatMap { Grounding.parse($0,name:name) }
        reconcile(at:date)
        return true
    }

    public mutating func reselect(_ key: String) { removedAt.remove(Safety.digest(Data(key.utf8))) }

    public mutating func unavailable(_ key: String, at date: Date = Date()) {
        guard documents.removeValue(forKey:key) != nil else { return }
        written[key] = nil
        dismiss(at:date)
    }

    public mutating func forget(_ key: String, at date: Date = Date()) {
        unavailable(key,at:date)
        verifiedAt[key] = nil
        removedAt.insert(Safety.digest(Data(key.utf8)))
    }

    /// A long turn may arrive after both its neighbors. Sweep by start time
    /// and count each later start once, independent of final delivery order.
    /// When the retention window rolls, keep the aggregate without old text.
    private mutating func markOverlaps(keepTotal: Bool = false) {
        if !keepTotal {
            turns.sort { a,b in a.start == b.start ? a.id < b.id : a.start < b.start }
        }
        var live = [Int]()
        for i in turns.indices {
            let turn = turns[i]
            live.removeAll { turns[$0].end - turn.start <= 0.12 }
            let marked = turn.end - turn.start > 0.12 && live.contains { j in
                turns[j].channel != turn.channel || turns[j].speaker != turn.speaker
            }
            if turn.interruption != marked {
                if !keepTotal { interruptions += marked ? 1 : -1 }
                turns[i].interruption = marked
            }
            live.append(i)
        }
    }

    public mutating func ingest(_ incoming: Turn, at date: Date = Date()) {
        guard !paused, incoming.channel.isSpeech, incoming.start.isFinite, incoming.end.isFinite,
              incoming.start >= 0, incoming.end >= incoming.start,
              discarded.isEmpty || !discarded.contains(Safety.digest(Data(incoming.id.utf8))) else { return }
        partials[incoming.channel] = nil
        guard profile?.blocks(incoming.text) != true, let clean = Safety.clean(incoming.text) else {
            filtered += 1
            if incoming.final, let old = turns.first(where:{ $0.id == incoming.id }), !old.edited {
                forgetTurn(incoming.id,at:date)
            }
            return
        }
        guard incoming.final else {
            partials[incoming.channel] = clean
            partialDates[incoming.channel] = date
            return
        }
        partialDates[incoming.channel] = nil
        var turn = incoming
        turn.text = clean
        if let existing = turns.firstIndex(where: { $0.id == turn.id }) {
            let prior = turns[existing]
            guard !prior.edited else { suppressed += 1; return }
            if prior.text.words == turn.text.words && prior.speaker == turn.speaker && prior.channel == turn.channel {
                // A timestamp adjustment can change overlap markers without
                // invalidating the sentence a person is currently reading.
                if prior.start != turn.start || prior.end != turn.end {
                    turns[existing].start = turn.start
                    turns[existing].end = turn.end
                    markOverlaps()
                    if prior.start != turn.start {
                        rebuildSpeech()
                        reconcile(at:date)
                    }
                }
                suppressed += 1
                return
            }
            // Streaming revisions have the same identity. A revision is not a
            // second interruption and must not renew the retention deadline.
            updateTurn(existing,with:turn,at:date)
            return
        }
        if turns.suffix(16).contains(where: {
            abs($0.start - turn.start) < 2 && $0.text.words == turn.text.words
        }) { suppressed += 1; return }
        turn.interruption = false
        turns.append(turn)
        markOverlaps()
        turnDates[turn.id] = date
        if turns.count > 600 {
            let oldest = turns.removeFirst()
            markOverlaps(keepTotal:true)
            turnDates[oldest.id] = nil
            spoken.removeAll { $0.citation.revision == oldest.id }
            if let r = reply, (r.prior+r.evidence).contains(where: { $0.revision == oldest.id }) { dismiss(at:date) }
        }
        if isQuestion(clean) {
            if automatic && turn.channel == .system {
                if turns.contains(where: { $0.channel == .system && $0.start > turn.start && isQuestion($0.text) }) {
                    suppressed += 1; return
                }
                ask(clean,at:date,remote:true)
            }
            return
        }
        indexTurn(turn,date:date)
        reconcile(at:date)
    }

    private func isQuestion(_ text: String) -> Bool {
        if Grounding.isQuestion(text) { return true }
        let parts = text.words
        let prefix = name.words
        guard !prefix.isEmpty,parts.starts(with:prefix) else { return false }
        return Grounding.isQuestion(parts.dropFirst(prefix.count).joined(separator:" "))
    }

    private mutating func indexTurn(_ turn: Turn,date: Date) {
        guard !isQuestion(turn.text) else { return }
        let cite = Citation(origin:turn.channel,label:turn.speaker,revision:turn.id,line:1,
                            quote:turn.text,date:date,time:turn.start,edited:turn.edited)
        for parsed in Grounding.parse(cite,name:name) {
            // The built-in recognizer labels the entire remote mix "Call".
            // Without a distinct tag, one caller cannot retract another's statement.
            let individual = cite.origin == .microphone || cite.label != "Call"
            if parsed.corrects && individual {
                // Explicitly corrected speech can supersede that speaker's own earlier
                // statement. It cannot erase another participant or a written source.
                spoken.removeAll {
                    $0.citation.origin == cite.origin && $0.citation.label == cite.label &&
                    ($0.citation.time ?? 0) < turn.start && Grounding.sameWork($0,parsed)
                }
            }
            if !individual || !spoken.contains(where: { $0.corrects && ($0.citation.time ?? 0) > turn.start &&
                $0.citation.label == cite.label && $0.citation.origin == cite.origin &&
                Grounding.sameWork($0,parsed)
            }) { spoken.append(parsed) }
        }
    }

    private mutating func rebuildSpeech() {
        spoken.removeAll(keepingCapacity:true)
        for t in turns {
            if let date = turnDates[t.id] { indexTurn(t,date:date) }
        }
    }

    private mutating func updateTurn(_ index: Int,with updated: Turn,at date: Date) {
        let original = turns[index]
        let wasQuestion = original.text == question
        let waiting = original.text == pending
        var corrected = updated
        corrected.interruption = original.interruption
        turns[index] = corrected
        markOverlaps()
        rebuildSpeech()
        if waiting { pending = nil }
        if wasQuestion { dismiss(at:date) }
        let newQuestion = isQuestion(updated.text) && updated.channel == .system
        if newQuestion && automatic && (wasQuestion || waiting || !isQuestion(original.text)) && !paused {
            ask(updated.text,at:date,force:wasQuestion,remote:true)
        } else {
            reconcile(at:date)
        }
        // A manual edit can remove sensitive text. Don't retain an older version.
        if updated.edited { reply?.prior.removeAll { $0.revision == updated.id } }
    }

    public mutating func edit(_ id: String,text: String,channel: Origin,speaker: String,at date: Date = Date()) throws {
        guard channel.isSpeech, let index = turns.firstIndex(where: { $0.id == id }),
              let heard = turnDates[id], date.timeIntervalSince(heard) < retention else { throw CueError.invalid }
        guard let clean = Safety.clean(text), profile?.blocks(clean) != true else { throw CueError.blocked }
        var next = turns[index]
        if channel == .microphone { next.speaker = "You" }
        else {
            guard let who = Safety.clean(speaker),who.count <= 36,profile?.blocks(who) != true,
                  !["you","i","me",name.lowercased()].contains(who.lowercased()) else { throw CueError.invalid }
            next.speaker = who
        }
        next.text = clean
        next.channel = channel
        next.edited = true
        updateTurn(index,with:next,at:date)
    }

    public mutating func forgetTurn(_ id: String,at date: Date = Date()) {
        guard turnDates.removeValue(forKey:id) != nil else { return }
        discarded.insert(Safety.digest(Data(id.utf8)))
        if turns.contains(where:{ $0.id == id && $0.interruption }) { interruptions -= 1 }
        turns.removeAll { $0.id == id }
        markOverlaps()
        rebuildSpeech()
        dismiss(at:date)
    }

    public mutating func perform(_ action: QuickAction, at date: Date = Date()) {
        guard !paused && !hidden else { return }
        if action == .answer { hotkey(at:date); return }
        selectedPrompt = nil
        mode = action
        subject.removeAll()
        remoteFirstPerson = false
        question = action.rawValue
        pending = nil
        askedAt = date
        generation &+= 1
        reply = Grounding.assist(action,turns:turns,claims:claims,now:date)
        changes += 1
        nextUpdate = date.addingTimeInterval(readingInterval)
    }

    public mutating func hotkey(at date: Date = Date()) {
        let latest = turns.last(where: { $0.channel == .system && isQuestion($0.text) })
        ask(latest?.text ?? question ?? turns.last(where: { $0.channel == .system })?.text ??
            "What did I build and what is the team status?",at:date,force:true,remote:latest != nil)
    }

    public mutating func ask(_ input: String, at date: Date = Date(), force: Bool = false, remote: Bool = false) {
        guard !paused, let safe = Safety.clean(input) else { return }
        if profile?.blocks(safe) == true {
            dismiss(at:date)
            filtered += 1
            askedAt = date
            question = "Private topic"
            reply = Reply(words:"Could we take that separately?",kind:.clarify,evidence:[],question:"Private topic")
            return
        }
        if !force {
            if safe.words == question?.words && date.timeIntervalSince(askedAt) < 20 ||
                safe.words.joined(separator:" ") == dismissed && date.timeIntervalSince(dismissedAt) < 15 {
                suppressed += 1
                return
            }
            if holding || date < nextUpdate {
                pending = safe; pendingAt = date; pendingRemote = remote; generation &+= 1; return
            }
        }
        pending = nil
        selectedPrompt = nil
        generation &+= 1
        let terms = Set(safe.words)
        let explicit = Grounding.topics(profile?.expand(safe) ?? safe,name:name)
        let referring = !terms.isDisjoint(with:["it","this","that","them","those","when","why","who"])
        if !explicit.isEmpty || !referring || mode != .answer || reply?.kind == .clarify ||
            date.timeIntervalSince(askedAt) > 45 || date < askedAt {
            subject = explicit
        }
        mode = .answer
        let possessive = !terms.isDisjoint(with:["my","mine"])
        let callerAction = safe.lowercased().range(of:#"\bi(?:'ve|’ve| have)?\s+(built|shipped|did|led|designed|owned|implemented|tested|wrote|delivered)\b"#,options:.regularExpression) != nil
        remoteFirstPerson = remote && (possessive || callerAction || terms.contains("i") && terms.isDisjoint(with:["you","your"]))
        askedAt = date
        question = safe
        let result = resolve(safe,at:date)
        if reply?.signature != result.signature {
            changes += 1
            nextUpdate = date.addingTimeInterval(readingInterval)
        } else { suppressed += 1 }
        reply = result
    }

    private mutating func reconcile(at date: Date) {
        generation &+= 1
        guard let q = question, let old = reply, !paused else { return }
        guard q != "Private topic" else { return }
        let revised = resolve(q,at:date)
        if revised.signature == old.signature && revised.evidence == old.evidence { return }
        if revised.signature == old.signature {
            reply = revised
            return
        }
        changes += 1
        reply = Reply(words:revised.words,kind:revised.kind == .clarify ? .clarify : .correction,
                      evidence:revised.evidence,question:q,prior:old.evidence.filter { $0.origin != .screen })
        if revised.kind == .answer {
            // After a clarification, a previously omitted personal clause is
            // unchanged. Emphasize only the speaker's actual correction.
            let clauses: [String] = claims.compactMap { claim in
                guard revised.evidence.contains(claim.citation), revised.words.contains(claim.spoken),
                      old.kind == .clarify ? claim.corrects : !old.words.contains(claim.spoken) else { return nil }
                return claim.spoken
            }
            reply?.emphasis = clauses
        }
        nextUpdate = date.addingTimeInterval(readingInterval)
    }

    /// A model can rank local evidence only. Neither its tokens nor a late result can
    /// replace a correction, bypass a conflict or introduce unsupported prose.
    public mutating func select(_ citationID: String, for version: UInt64, at date: Date = Date()) {
        guard !paused, !hidden, !holding, generation == version, let q = question,
              let old = reply, old.kind == .answer, claims.contains(where: { $0.citation.id == citationID }) else { return }
        let candidate = resolve(q,at:date,preferred:citationID)
        guard candidate.kind == .answer, candidate.signature != old.signature, date.timeIntervalSince(askedAt) < 1 else { return }
        changes += 1
        reply = candidate
    }
}

public enum Rehearsal {
    public static let question = "What did you build for search and what did the team ship?"
    public static let first = "The team shipped search on Friday."
    public static let revision = "The team plans to ship search on Monday."
    public static let contribution = "I built the search index."
    public static let dispute = "The team shipped search yesterday."
    public static let expected = "I built the search index. The team plans to ship search on Monday."
    public static func note(_ text: String, at date: Date) -> Document {
        Document(key:"rehearsal", origin:.obsidian, label:"Rollout.md", text:"# Search\n\n\(text)\n", date:date)
    }
    public static func step(_ index: Int, into meeting: inout Meeting, at date: Date = Date()) {
        switch index {
        case 0:
            meeting.replace(note(first,at:date),at:date)
            meeting.ingest(Turn(.microphone,contribution,at:1,duration:2.4),at:date)
        case 1:
            meeting.ingest(Turn(.system,question,at:3,duration:3.1,speaker:"Call 1"),at:date)
        case 2: meeting.replace(note(revision,at:date),at:date)
        case 3: meeting.ingest(Turn(.system,dispute,at:12,speaker:"Call 2"),at:date)
        default: break
        }
    }
}
