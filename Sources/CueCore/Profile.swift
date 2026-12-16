import Foundation
import CryptoKit

public enum DetailLevel: String, Codable, CaseIterable, Sendable {
    case quick = "One line"
    case natural = "Two sentences"
}

public enum AnswerOrder: String, Codable, CaseIterable, Sendable {
    case person = "My work first"
    case team = "Team update first"
}

public struct TalkingPoint: Codable, Identifiable, Sendable, Equatable {
    public var id = UUID()
    public var question = ""
    public var response = ""
    public var short = ""
    public var detail: String?
    public var enabled = true
    public init(_ trigger: String = "", _ response: String = "", short: String = "") {
        self.question = trigger
        self.response = response
        self.short = short
    }
}

/// Only user-approved text. A workspace is a boundary, never a global search result.
public struct Profile: Codable, Identifiable, Equatable, Sendable {
    public var id = UUID()
    public var workspace = "Personal"
    public var name = "Nazeeh"
    public var role = ""
    public var handle = ""
    public var introduction = ""
    public var focus = ""
    public var facts = ""
    public var aliases = ""
    public var excluded = ""
    public var points: [TalkingPoint] = []
    public var length = DetailLevel.natural
    public var order = AnswerOrder.person
    public var reviewed = Date()
    public init() {}

    public var excludedTerms: [String] {
        excluded.components(separatedBy:CharacterSet(charactersIn:",\n")).map(\.trimmed).filter { !$0.isEmpty }
    }
    func canonical(_ input: String) -> String {
        input.folding(options:[.diacriticInsensitive,.caseInsensitive],locale:Locale(identifier:"en_US_POSIX"))
            .words.joined(separator:" ")
    }
    public func blocks(_ text: String) -> Bool {
        guard !excluded.isEmpty else { return false }
        let normalized = " " + canonical(text) + " "
        return excludedTerms.contains { term in
            let needle = canonical(term)
            return !needle.isEmpty && normalized.contains(" " + needle + " ")
        }
    }
    /// Alias lines have the form "customer name = short name". Used only to
    /// match questions. The proof always retains the original phrasing.
    func expand(_ question: String) -> String {
        var result = question
        for raw in aliases.split(separator:"\n").prefix(40) {
            let pair = raw.components(separatedBy:"=").map(\.trimmed)
            guard pair.count == 2, !pair[0].isEmpty, !pair[1].isEmpty,
                  !blocks(pair[0]), !blocks(pair[1]) else { continue }
            let pattern = "(?i)\\b" + NSRegularExpression.escapedPattern(for:pair[0]) + "\\b"
            result = result.replacingOccurrences(of:pattern,
                        with:NSRegularExpression.escapedTemplate(for:pair[1]),options:.regularExpression)
            if result.count > 420 { return question }
        }
        return result
    }
    public func validated() throws -> Profile {
        guard !name.trimmed.isEmpty, !workspace.trimmed.isEmpty, name.count <= 48, workspace.count <= 64,
              role.count <= 100, introduction.count <= 178, focus.count <= 178,
              handle.isEmpty || handle.range(of:#"^[a-zA-Z0-9][a-zA-Z0-9-]{0,38}$"#,options:.regularExpression) != nil,
              points.count <= 100, facts.utf8.count <= 80_000, aliases.count <= 2000, excluded.count <= 2400,
              Set(points.map(\.id)).count == points.count else { throw ProfileProblem.format }
        let privateFields = [name,workspace,role,handle,introduction,focus]
        let lines = (facts+"\n"+aliases).components(separatedBy:.newlines)
        for text in privateFields + lines where !text.trimmed.isEmpty {
            guard Safety.clean(text) != nil else { throw ProfileProblem.sensitive }
        }
        for line in aliases.split(separator:"\n") {
            let pair = line.components(separatedBy:"=").map(\.trimmed)
            guard pair.count == 2, pair.allSatisfy({ !$0.isEmpty && $0.count <= 72 }) else { throw ProfileProblem.alias }
        }
        for point in points {
            guard point.detailIssue(in:self) == nil else { throw ProfileProblem.detail }
            guard !point.question.trimmed.isEmpty, !point.response.trimmed.isEmpty,
                  point.question.count <= 350, point.response.count <= 178, point.short.count <= 110 else {
                throw ProfileProblem.point
            }
            for text in [point.question,point.response,point.short] where !text.trimmed.isEmpty {
                guard Safety.clean(text) != nil else { throw ProfileProblem.sensitive }
            }
        }
        var cleaned = self
        cleaned.name = name.trimmed
        cleaned.workspace = workspace.trimmed
        return cleaned
    }

    public var statements: [Citation] {
        let revision = Safety.digest(Data(facts.utf8))
        return facts.components(separatedBy:"\n").enumerated().compactMap { i,text in
            guard !blocks(text), let safe = Safety.clean(text) else { return nil }
            return Citation(origin:.profile,label:"\(workspace) · Work",revision:revision,line:i+1,quote:safe,date:reviewed)
        }
    }

    private func speak(_ text: String, label: String, question: String, line: Int = 1) -> Reply? {
        guard let clean = Safety.clean(text), !blocks(clean), !blocks(label) else { return nil }
        let excerpt = length == .quick ? String(clean.components(separatedBy:". ").first ?? clean) : clean
        let cite = Citation(origin:.profile,label:"\(workspace) · \(label)",revision:Safety.digest(Data(clean.utf8)),
                            line:line,quote:clean,date:reviewed)
        return Reply(words:excerpt.sentence,kind:.answer,evidence:[cite],question:question)
    }

    func personalReply(to raw: String) -> Reply? {
        let q = expand(raw)
        let tokens = Set(q.words)
        guard !blocks(q), !Self.releaseLanguage(q), !tokens.contains("team") else { return nil }
        let normalized = canonical(q)
        var matches = [(Double,Int,TalkingPoint)]()
        for (i,point) in points.enumerated() where point.enabled && !blocks(point.question) && !blocks(point.response) {
            guard !Self.releaseLanguage(point.response), !Self.releaseLanguage(point.short) else { continue }
            let score = point.question.components(separatedBy:"|").map { variant -> Double in
                let trigger = canonical(expand(variant))
                if trigger == normalized { return 1 }
                let filler: Set<String> = ["did","your","you","my","please","do","does","are","me","we","could","would","a",
                                           "the","i","an","to","about","can","tell","what","how","is","us","have"]
                let expected = Set(trigger.words).subtracting(filler)
                let asked = tokens.subtracting(filler)
                guard !expected.isEmpty, expected.isSubset(of:asked), !asked.isEmpty else { return 0 }
                return Double(expected.count)/Double(asked.count)
            }.max() ?? 0
            if score >= 0.72 { matches.append((score,i,point)) }
        }
        matches.sort { $0.0 > $1.0 }
        if let best = matches.first {
            if matches.count > 1 && matches[1].0 == best.0 && matches[1].2.response != best.2.response {
                return Reply(words:"Which example would be most useful here?",kind:.clarify,evidence:[],question:raw)
            }
            let body = length == .quick && !best.2.short.trimmed.isEmpty ? best.2.short : best.2.response
            return speak(body,label:"Approved answer",question:raw,line:best.1+1)
        }
        let intro = ["tell me about yourself","tell us about yourself","introduce yourself","who are you",
                     "walk me through your background","give us your background","what is your background"]
        if intro.contains(where:normalized.hasSuffix), !Self.releaseLanguage(introduction) {
            return speak(introduction,label:"Introduction",question:raw)
        }
        let rolePrompts = ["what do you do","what is your role","what s your role","what is your job","what do you do for work"]
        if rolePrompts.contains(where:normalized.hasSuffix), !role.trimmed.isEmpty {
            return speak("My role is \(role.trimmed).",label:"Role",question:raw)
        }
        let goals = ["what are you working on","what are your priorities","what is your focus","what are you focused on",
                     "what are you working on now","what are you working on right now","what is your current focus"]
        if goals.contains(where:normalized.hasSuffix), !Self.releaseLanguage(focus) {
            return speak(focus,label:"Current focus",question:raw)
        }
        return nil
    }

    static func releaseLanguage(_ text: String) -> Bool {
        let status: Set<String> = ["ship","shipped","shipping","ships","release","released","launch","launched","deploy",
                                   "deployed","live","production","rollback","deadline","when","date","rollout"]
        return !Set(text.words).isDisjoint(with:status)
    }

    public func preview(_ input: String) -> Reply? {
        var session = Meeting(name:name)
        session.apply(self)
        session.ask(input,force:true)
        return session.reply
    }
}

public enum ProfileProblem: String, LocalizedError {
    case sensitive = "Remove credentials, links, email addresses or overly long lines before saving."
    case format = "Check the name, workspace, handle and length limits."
    case point = "Give each question a response of up to 178 characters. Short replies can use up to 110."
    case detail = "Check the extra lines in Answers for length, private topics or status claims."
    case alias = "Use one alias per line, such as Compass = Search."
    case importFormat = "No new pairs found. Put Q and A on adjacent lines, omit release claims and keep answers under 179 characters."
    case locked = "Couldn’t unlock the saved profiles. Your existing file was left untouched."
    case unsupported = "These profiles need a newer version of Cue."
    public var errorDescription: String? { rawValue }
}

public struct ProfileBook: Codable, Equatable {
    var version = 1
    public var profiles = [Profile]()
    public var selected: UUID?
    public init() {}
    public mutating func put(_ profile: Profile) throws {
        let value = try profile.validated()
        if let index = profiles.firstIndex(where:{ $0.id == value.id }) { profiles[index] = value }
        else { profiles.append(value) }
        selected = value.id
    }
    public mutating func remove(_ id: UUID) {
        profiles.removeAll { $0.id == id }
        if id == selected { selected = profiles.first?.id }
    }
    public func seal(with key: SymmetricKey) throws -> Data {
        let data = try JSONEncoder().encode(self)
        guard let sealed = try AES.GCM.seal(data,using:key,authenticating:Data("Cue.profiles.v1".utf8)).combined else {
            throw ProfileProblem.locked
        }
        return sealed
    }
    public static func open(_ bytes: Data,with key: SymmetricKey) throws -> ProfileBook {
        let box = try AES.GCM.SealedBox(combined:bytes)
        let data = try AES.GCM.open(box,using:key,authenticating:Data("Cue.profiles.v1".utf8))
        let book = try JSONDecoder().decode(ProfileBook.self,from:data)
        guard book.version == 1 else { throw ProfileProblem.unsupported }
        return book
    }
}

public struct ProfileStore {
    let url: URL
    public init() {
        url = FileManager.default.urls(for:.applicationSupportDirectory,in:.userDomainMask)[0]
            .appendingPathComponent("io.github.nazeeh111.Cue/profiles.cue")
    }
    public var exists: Bool { FileManager.default.fileExists(atPath:url.path) }
    private func key(create: Bool) throws -> SymmetricKey {
        if let secret = try Credential.profileKey.read(), let bytes = Data(base64Encoded:secret), bytes.count == 32 {
            return SymmetricKey(data:bytes)
        }
        guard create && !exists else { throw ProfileProblem.locked }
        let key = SymmetricKey(size:.bits256)
        try Credential.profileKey.save(key.withUnsafeBytes { Data($0).base64EncodedString() })
        return key
    }
    public func load() throws -> ProfileBook {
        guard exists else { return ProfileBook() }
        let data = try Data(contentsOf:url)
        return try ProfileBook.open(data,with:key(create:false))
    }
    public func save(_ value: ProfileBook) throws {
        let fm = FileManager.default
        if value.profiles.isEmpty {
            if exists { try fm.removeItem(at:url) }
            try Credential.profileKey.remove()
            return
        }
        if exists { _ = try load() }
        try fm.createDirectory(at:url.deletingLastPathComponent(),withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
        let key = try key(create:true)
        let sealed = try value.seal(with:key)
        try sealed.write(to:url,options:.atomic)
        try fm.setAttributes([.posixPermissions:0o600],ofItemAtPath:url.path)
        guard try load() == value else { throw ProfileProblem.locked }
    }
}
