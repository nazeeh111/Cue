import Foundation

/// This feed is intentionally limited to the public fields of commit metadata.
/// An exact GitHub login can support authorship. No commit proves a deployment.
public struct CommitFeed: Equatable, Sendable {
    public let repo: String
    public let ref: String
    public let login: String
    public var key: String { "history/\(repo)/\(ref)" }
    public init(repo: String,ref: String = "",login: String = "") throws {
        _ = try GitHubSource(repo:repo,file:"README.md",ref:ref)
        guard login.isEmpty || login.range(of:#"^[A-Za-z0-9][A-Za-z0-9-]{0,38}$"#,options:.regularExpression) != nil else { throw CueError.invalid }
        self.repo = repo
        self.ref = ref
        self.login = login
    }
    public func load(token: String? = nil,fetch: (URLRequest) async throws -> Data = Transport.read) async throws -> Document {
        struct Row: Decodable {
            struct Metadata: Decodable {
                struct Stamp: Decodable { let date: Date }
                let committer: Stamp
                let message: String
            }
            struct Author: Decodable { let login: String }
            let sha: String
            let commit: Metadata
            let author: Author?
        }
        var components = URLComponents()
        components.scheme = "https"
        components.host = "api.github.com"
        components.path = "/repos/\(repo)/commits"
        var query = [URLQueryItem(name:"per_page",value:ref.isEmpty ? "12" : "1")]
        if !ref.isEmpty { query.append(.init(name:"sha",value:ref)) }
        components.queryItems = query
        guard let url = components.url else { throw CueError.invalid }
        var request = URLRequest(url:url,timeoutInterval:10)
        request.httpMethod = "GET"
        request.setValue("Cue-macOS",forHTTPHeaderField:"User-Agent")
        request.setValue("application/vnd.github+json",forHTTPHeaderField:"Accept")
        if let token { request.setValue("Bearer \(token)",forHTTPHeaderField:"Authorization") }
        let data = try await fetch(request)
        try Task.checkCancellation()
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let rows = try decoder.decode([Row].self,from:data)
        guard let newest = rows.first, ref.isEmpty || newest.sha == ref.lowercased(),
              rows.count <= 12 else { throw CueError.invalidResponse }
        var evidence = [Citation]()
        for row in rows {
            guard row.sha.range(of:#"^[a-f0-9]{40}$"#,options:.regularExpression) != nil else { throw CueError.invalidResponse }
            guard let first = row.commit.message.components(separatedBy:.newlines).first,
                  let title = Safety.clean(first),title.count <= 112,!title.lowercased().hasPrefix("merge ") else { continue }
            let user = row.author?.login ?? ""
            let mine = !login.isEmpty && user.lowercased() == login.lowercased()
            let link = URL(string:"https://github.com/\(repo)/commit/\(row.sha)")
            let label = user.isEmpty ? repo : "\(repo) · @\(user)"
            let source = Citation(origin:.github,label:label,revision:row.sha,line:1,quote:title,
                                  date:row.commit.committer.date,url:link,author:mine ? .personal : .unknown)
            evidence.append(source)
        }
        return Document(key:key,revision:newest.sha,date:newest.commit.committer.date,commits:evidence)
    }
}

public enum QuickAction: String, CaseIterable {
    case answer = "Answer"
    case catchUp = "Catch up"
    case followUp = "Ask back"
    case nextStep = "Next step"
}

extension Grounding {
    static func assist(_ action: QuickAction, turns: [Turn], claims: [Claim], now: Date) -> Reply {
        let fresh = claims.filter {
            now.timeIntervalSince($0.citation.date) <= 30*86400 && $0.citation.date <= now.addingTimeInterval(300)
        }.sorted { $0.citation.date > $1.citation.date }
        func ask(_ words: String, _ proof: [Citation] = []) -> Reply {
            Reply(words:words,kind:.clarify,evidence:proof,question:action.rawValue)
        }
        if action == .followUp {
            if let plan = fresh.first(where:{ $0.stage == .plan }) {
                return ask("What needs to happen before we can call that shipped?",[plan.citation])
            }
            if let last = fresh.first {
                return ask("What would you like me to verify next?",[last.citation])
            }
            return ask("Which decision would be most useful to make today?")
        }
        let candidate = fresh.first { action == .nextStep ? $0.stage == .plan : $0.citation.origin.isSpeech }
        guard let claim = candidate else {
            return ask(action == .nextStep ? "Who will take the next step, and when should we check back?" :
                "Could you recap the last decision for me?")
        }
        if let denied = denial(of:claim,in:fresh,now:now) {
            return ask("Can we confirm the corrected date before I use it?",[claim.citation,denied.citation])
        }
        if claim.stage == .deniedContribution {
            let others = fresh.first(where:{ deniesCredit(claim,$0) }).map { [$0.citation] } ?? []
            return ask("Can we confirm who owned that part of the work?",[claim.citation] + others)
        }
        if claim.stage == .uncertain {
            return ask("Can we confirm what’s live in production and what’s still planned?",[claim.citation])
        }
        if let other = fresh.first(where:{ claim != $0 && incompatible(claim,$0) }) {
            return ask("Which update should we use before we move on?",[claim.citation,other.citation])
        }
        return Reply(words:claim.spoken,kind:.answer,evidence:[claim.citation],question:action.rawValue)
    }
}
