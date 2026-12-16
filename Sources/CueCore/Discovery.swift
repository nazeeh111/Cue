import Foundation

/// Parse the address locally. A pasted URL is never a request destination.
public struct RepositoryAddress: Equatable, Sendable {
    public let name: String
    public let file: String?
    public let revision: String?
    public let commit: Bool

    public init(_ raw: String) throws {
        let entry = raw.trimmed
        var path = entry
        if entry.hasPrefix("https://") {
            guard let url = URLComponents(string:entry), url.host?.lowercased() == "github.com",
                  url.user == nil, url.password == nil, url.port == nil, url.query == nil,
                  url.fragment == nil || url.fragment?.range(of:#"^L[0-9]+(-L[0-9]+)?$"#,options:.regularExpression) != nil,
                  !url.percentEncodedPath.lowercased().contains("%2f") else { throw CueError.invalid }
            path = String(url.path.dropFirst())
        }
        if path.last == "/" { path.removeLast() }
        let pieces = path.components(separatedBy:"/")
        guard pieces.count >= 2, !pieces.contains("") else { throw CueError.invalid }
        let repo = pieces.prefix(2).joined(separator:"/")
        var selected: String?
        var pin: String?
        if pieces.count == 4, pieces[2] == "commit" {
            pin = pieces[3]
        } else if pieces.count >= 5, pieces[2] == "blob" {
            // Accept only immutable file links. Never silently follow a
            // different branch when the person pasted a branch URL.
            pin = pieces[3]
            selected = pieces.dropFirst(4).joined(separator:"/")
        } else if pieces.count != 2 { throw CueError.invalid }
        _ = try GitHubSource(repo:repo,file:selected ?? "README.md",ref:pin ?? "")
        name = repo
        file = selected
        revision = pin?.lowercased()
        commit = selected == nil && pin != nil
    }
}

public enum Discovery {
    public static func repositories(owner: String, fetch: (URLRequest) async throws -> Data = Transport.read) async throws -> [String] {
        let login = owner.trimmed
        guard login.range(of:#"^[A-Za-z0-9][A-Za-z0-9-]{0,38}$"#,options:.regularExpression) != nil,
              let url = URL(string:"https://api.github.com/users/\(login)/repos?type=owner&sort=pushed&per_page=30")
        else { throw CueError.invalid }
        var request = URLRequest(url:url,timeoutInterval:12)
        request.setValue("Cue-macOS",forHTTPHeaderField:"User-Agent")
        request.httpMethod = "GET"
        struct Repo: Decodable { let full_name:String; let isPrivate:Bool
            enum CodingKeys: String, CodingKey { case full_name; case isPrivate = "private" }
        }
        let data = try await fetch(request)
        try Task.checkCancellation()
        guard data.count <= 1_048_576 else { throw CueError.tooLarge }
        var seen = Set<String>()
        return try JSONDecoder().decode([Repo].self,from:data).prefix(30).compactMap { item in
            guard !item.isPrivate, item.full_name.lowercased().hasPrefix(login.lowercased()+"/"),
                  let address = try? RepositoryAddress(item.full_name), address.name == item.full_name,
                  Safety.clean(address.name) != nil, seen.insert(address.name).inserted else { return nil }
            return address.name
        }
    }

    public static func models(fetch: (URLRequest) async throws -> Data = Transport.read) async throws -> [String] {
        struct Item: Decodable { let name:String; let remote_model:String?; let remote_host:String? }
        struct Listing: Decodable { let models:[Item] }
        let data = try await fetch(URLRequest(url:URL(string:"http://127.0.0.1:11434/api/tags")!,timeoutInterval:5))
        try Task.checkCancellation()
        guard data.count < 1_048_576 else { throw CueError.tooLarge }
        let items = try JSONDecoder().decode(Listing.self,from:data).models
        return Set(items.compactMap { item -> String? in
            guard item.remote_host == nil, item.remote_model == nil, !item.name.lowercased().contains("cloud"),
                  item.name.range(of:#"^[a-zA-Z0-9][a-zA-Z0-9._/:-]{0,119}$"#,options:.regularExpression) != nil,
                  Safety.clean(item.name) != nil else { return nil }
            return item.name
        }).sorted()
    }

    public static func codex() -> URL? {
        let paths = ["/Applications/ChatGPT.app/Contents/Resources/codex-cli/bin/codex",
                     "/Applications/Codex.app/Contents/Resources/codex",
                     "/opt/homebrew/bin/codex","/usr/local/bin/codex",
                     FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".local/bin/codex").path]
        return paths.first(where:FileManager.default.isExecutableFile(atPath:)).map { URL(fileURLWithPath:$0) }
    }
}
