import Foundation

/// Holds a rolling, memory-only transcript and one pinned suggestion. All entry points
/// take an explicit date so that timing, expiry and correction tests need no sleeps.
public struct Meeting {
    public var name: String
    public var automatic = true
    public var retention: TimeInterval = 1800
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
    private var partialDates = [Origin:Date]()
    private var removedAt = Set<String>()
    private var turnDates = [String:Date]()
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
        let options = (hidden,automatic,retention)
        self = Meeting(name:identity?.name ?? "Nazeeh")
        (hidden,automatic,retention) = options
        generation = prior &+ 1
        profile = identity
        personal = identity?.statements.flatMap { Grounding.parse($0,name:name) } ?? []
    }
    private func resolve(_ question: String,at date: Date,preferred: String? = nil) -> Reply {
        if mode != .answer { return Grounding.assist(mode,turns:turns,claims:claims,now:date) }
        let prompt = profile?.expand(question) ?? question
        let local = Grounding.resolve(question:prompt,claims:claims,name:name,now:date,preferred:preferred)
        if let approved = profile?.personalReply(to:question) {
            let conflict = local.kind == .clarify && local.evidence.count >= 2
            if !conflict { return approved }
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
        mode = .answer
        dismissed = question?.words.joined(separator:" ") ?? ""
        dismissedAt = date
        reply = nil
        question = nil
        pending = nil
        holding = false
        nextUpdate = .distantPast
        generation &+= 1
    }
    public mutating func erase() {
        let old = generation
        let config = (automatic,retention,hidden)
        self = Meeting(name:name)
        (automatic,retention,hidden) = config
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
            if let r = reply, (r.evidence + r.prior).contains(where:{ expired.contains($0.revision) }) { dismiss(at:date) }
        }
        if date.timeIntervalSince(askedAt) >= min(retention,90) && question != nil { dismiss(at:date) }
        if pending == nil && !paused { pending = savedPending }
        if !holding && !paused && date >= nextUpdate, let latest = pending {
            pending = nil
            ask(latest,at:date,force:true)
        }
    }

    /// Replacing a document removes all superseded claims, including deleted lines.
    @discardableResult public mutating func replace(_ source: Document, at date: Date = Date()) -> Bool {
        if removedAt.contains(source.key) { return false }
        if let prior = documents[source.key] {
            guard source.date >= prior.date, source.revision != prior.revision || source.date != prior.date else { return false }
        }
        let clean = profile.map { source.excluding($0) } ?? source
        documents[source.key] = clean
        written[source.key] = clean.citations.flatMap { Grounding.parse($0,name:name) }
        reconcile(at:date)
        return true
    }

    public mutating func reselect(_ key: String) { removedAt.remove(key) }

    public mutating func forget(_ key: String, at date: Date = Date()) {
        documents[key] = nil
        written[key] = nil
        removedAt.insert(key)
        // Clear the card, including prior versions and any pending comparison.
        dismiss(at:date)
    }

    public mutating func ingest(_ incoming: Turn, at date: Date = Date()) {
        guard !paused, incoming.channel.isSpeech else { return }
        partials[incoming.channel] = nil
        guard profile?.blocks(incoming.text) != true, let clean = Safety.clean(incoming.text) else { filtered += 1; return }
        guard incoming.final else {
            partials[incoming.channel] = clean
            partialDates[incoming.channel] = date
            return
        }
        partialDates[incoming.channel] = nil
        var turn = incoming
        turn.text = clean
        if let existing = turns.firstIndex(where: { $0.id == turn.id }) {
            guard turns[existing].text != turn.text else { suppressed += 1; return }
            if turns[existing].text.words == turn.text.words { suppressed += 1; return }
            let replaced = turns.remove(at:existing)
            if question == replaced.text && !Grounding.isQuestion(turn.text) {
                dismiss(at:date)
            }
            spoken.removeAll { $0.citation.revision == turn.id }
        }
        if turns.suffix(16).contains(where: {
            abs($0.start - turn.start) < 2 && $0.text.words == turn.text.words
        }) { suppressed += 1; return }
        if let i = turns.indices.reversed().first(where: {
            let other = turns[$0]
            return (turn.channel != other.channel || turn.speaker != other.speaker)
                && min(turn.end,other.end) - max(turn.start,other.start) > 0.12
        }) {
            if turn.start >= turns[i].start { turn.interruption = true }
            else { turns[i].interruption = true }
            interruptions += 1
        }
        turns.append(turn)
        turns.sort { $0.start < $1.start }
        turnDates[turn.id] = date
        if turns.count > 600 {
            let oldest = turns.removeFirst()
            turnDates[oldest.id] = nil
            spoken.removeAll { $0.citation.revision == oldest.id }
        }
        if Grounding.isQuestion(clean) {
            if automatic && turn.channel == .system {
                if turns.contains(where: { $0.channel == .system && $0.start > turn.start && Grounding.isQuestion($0.text) }) {
                    suppressed += 1; return
                }
                ask(clean,at:date)
            }
            return
        }
        let cite = Citation(origin:turn.channel,label:turn.speaker,revision:turn.id,line:1,
                            quote:clean,date:date,time:turn.start)
        for parsed in Grounding.parse(cite,name:name) {
            if parsed.corrects {
                // Explicitly corrected speech can supersede that speaker's own earlier
                // statement. It cannot erase another participant or a written source.
                spoken.removeAll {
                    $0.citation.origin == cite.origin && $0.citation.label == cite.label &&
                    ($0.citation.time ?? 0) < turn.start && Grounding.overlap($0,parsed) &&
                    (Grounding.status($0) == Grounding.status(parsed)) && $0.owner == parsed.owner
                }
            }
            if !spoken.contains(where: { $0.corrects && ($0.citation.time ?? 0) > turn.start &&
                $0.citation.label == cite.label && $0.citation.origin == cite.origin &&
                Grounding.overlap($0,parsed) && $0.owner == parsed.owner && Grounding.status($0) == Grounding.status(parsed)
            }) { spoken.append(parsed) }
        }
        reconcile(at:date)
    }

    public mutating func perform(_ action: QuickAction, at date: Date = Date()) {
        guard !paused && !hidden else { return }
        if action == .answer { hotkey(at:date); return }
        mode = action
        question = action.rawValue
        pending = nil
        askedAt = date
        generation &+= 1
        reply = Grounding.assist(action,turns:turns,claims:claims,now:date)
        changes += 1
        nextUpdate = date.addingTimeInterval(4)
    }

    public mutating func hotkey(at date: Date = Date()) {
        let latest = turns.last(where: { $0.channel == .system && Grounding.isQuestion($0.text) })
        ask(latest?.text ?? question ?? turns.last(where: { $0.channel == .system })?.text ??
            "What did I build and what is the team status?",at:date,force:true)
    }

    public mutating func ask(_ input: String, at date: Date = Date(), force: Bool = false) {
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
                pending = safe; pendingAt = date; generation &+= 1; return
            }
        }
        pending = nil
        generation &+= 1
        mode = .answer
        askedAt = date
        question = safe
        let result = resolve(safe,at:date)
        if reply?.signature != result.signature {
            changes += 1
            nextUpdate = date.addingTimeInterval(4)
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
        nextUpdate = date.addingTimeInterval(4)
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
