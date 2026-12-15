import Foundation
import Security

public enum CueError: String, LocalizedError, Equatable {
    case invalid = "Choose a regular Markdown file or a valid GitHub repository and path."
    case blocked = "This file is restricted. Choose another source."
    case tooLarge = "This source is too large. Choose a Markdown file under 256 KB."
    case credentials = "Check your credential and its read permissions."
    case keychain = "Keychain access failed. No credential was saved to disk by Cue."
    case limit = "Rate limit or quota reached. Check the provider before retrying."
    case offline = "Service unavailable. Check the connection."
    case invalidResponse = "The service did not return a usable result."
    case timeout = "The service took too long. Local answers are still available."
    case speech = "English speech recognition is unavailable. Check the on-device model or select streaming."
    case permission = "Recording access is off. Review Privacy & Security in System Settings."
    case consent = "Confirm consent for the selected inputs first."
    case unavailable = "This option is unavailable on this Mac."
    case application = "The selected app is unavailable. Choose the call app again in Audio & timing."
    case stopped = "Capture stopped because the input changed or disconnected. Check the input and start again."
    case budget = "The session limit was reached. Capture has paused."
    public var errorDescription: String? { rawValue }
    public static func message(_ error: Error) -> String {
        if let issue = error as? CueError { return issue.rawValue }
        if (error as? URLError)?.code == .timedOut { return timeout.rawValue }
        return offline.rawValue
    }
    public static func check(_ response: URLResponse) throws {
        guard let http = response as? HTTPURLResponse else { throw invalidResponse }
        switch http.statusCode {
        case 200...299: return
        case 402,429: throw limit
        case 403 where http.value(forHTTPHeaderField:"X-RateLimit-Remaining") == "0": throw limit
        case 401,403: throw credentials
        case 404: throw invalid
        case 408,504: throw timeout
        default: throw offline
        }
    }
}

public enum Credential: String, CaseIterable {
    case github, streaming, assistant, profileKey
    private var query: [String:Any] {
        [kSecClass as String:kSecClassGenericPassword,
         kSecAttrService as String:"io.github.nazeeh111.Cue",
         kSecAttrAccount as String:rawValue,
         kSecAttrSynchronizable as String:false]
    }
    public func read() throws -> String? {
        var q = query
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var value: CFTypeRef?
        let status = SecItemCopyMatching(q as CFDictionary, &value)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = value as? Data, let string = String(data:data, encoding:.utf8) else { throw CueError.keychain }
        return string
    }
    public func save(_ secret: String) throws {
        guard !secret.trimmed.isEmpty, secret.utf8.count < 2048,
              secret.allSatisfy({ $0.isASCII && !$0.isWhitespace && !$0.isNewline }) else { throw CueError.credentials }
        var q = query
        let values = [kSecValueData as String:Data(secret.utf8)]
        let status = SecItemUpdate(q as CFDictionary,values as CFDictionary)
        if status == errSecItemNotFound {
            q[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
            q[kSecValueData as String] = Data(secret.utf8)
            guard SecItemAdd(q as CFDictionary,nil) == errSecSuccess else { throw CueError.keychain }
        } else if status != errSecSuccess { throw CueError.keychain }
    }
    public func remove() throws {
        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw CueError.keychain }
    }
}

final class NoRedirect: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}

public enum Transport {
    static func ephemeral() -> URLSession {
        let config = URLSessionConfiguration.ephemeral
        config.urlCache = nil
        config.urlCredentialStorage = nil
        config.httpCookieStorage = nil
        config.httpShouldSetCookies = false
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        config.timeoutIntervalForRequest = 12
        config.waitsForConnectivity = false
        return URLSession(configuration:config,delegate:NoRedirect(),delegateQueue:nil)
    }

    public static func read(_ request: URLRequest) async throws -> Data {
        do { return try await viaSession(request) }
        catch let failure as URLError {
            guard canUsePublicReader(request,failure.code) else { throw failure }
            try Task.checkCancellation()
            return try await publicReader(request)
        }
    }

    /// Some hosts have a system HTTPS proxy but lack a working URLSession DNS
    /// resolver. Restrict this secondary transport to the same public GET. Never
    /// pass a credential, a header, a request body or a caller-supplied command.
    static func canUsePublicReader(_ r: URLRequest,_ code: URLError.Code) -> Bool {
        guard [.cannotFindHost,.dnsLookupFailed].contains(code), let url = r.url,
              url.scheme == "https", url.host == "api.github.com", url.user == nil,
              url.password == nil, url.port == nil, url.fragment == nil,
              url.path.hasPrefix("/repos/"), r.httpMethod == "GET", r.httpBody == nil,
              r.value(forHTTPHeaderField:"Authorization") == nil,
              r.value(forHTTPHeaderField:"Cookie") == nil else { return false }
        return true
    }
    private static func publicReader(_ request: URLRequest) async throws -> Data {
        guard let url = request.url else { throw CueError.invalid }
        let process = Process()
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        process.standardInput = FileHandle.nullDevice
        process.executableURL = URL(fileURLWithPath:"/usr/bin/curl")
        process.arguments = ["-q","--silent","--fail","--proto","=https","--max-time","15","--max-filesize","1048576",
                             "-A","Cue-macOS","-H","Accept: application/vnd.github+json","--url",url.absoluteString]
        try Task.checkCancellation()
        try process.run()
        return try await withTaskCancellationHandler(operation:{
            let data = try pipe.fileHandleForReading.readToEnd() ?? Data()
            process.waitUntilExit()
            try Task.checkCancellation()
            guard process.terminationStatus == 0, data.count <= 1_048_576 else { throw CueError.offline }
            return data
        },onCancel:{ if process.isRunning { process.terminate() } })
    }
    private static func viaSession(_ request: URLRequest) async throws -> Data {
        let session = ephemeral()
        defer { session.invalidateAndCancel() }
        let (bytes, response) = try await session.bytes(for:request)
        try CueError.check(response)
        guard response.expectedContentLength <= 1_048_576 else { throw CueError.tooLarge }
        var result = Data()
        for try await b in bytes {
            if result.count >= 1_048_576 { throw CueError.tooLarge }
            result.append(b)
        }
        try Task.checkCancellation()
        return result
    }
}

public enum NoteReader {
    public static func validate(_ path: String) throws {
        let parts = path.lowercased().split(separator:"/",omittingEmptySubsequences:false)
        guard let file = parts.last, file.hasSuffix(".md"), file.count > 3,
              !parts.contains(where: { $0.isEmpty || $0.hasPrefix(".") || $0.contains("\\") }),
              !parts.contains(where: { ["private","restricted","credentials","auth","secrets","passwords","keychains","confidential"].contains(String($0)) }),
              !["password","credential","secret","keychain","auth.json","restricted","private","confidential"].contains(where: { file.contains($0) }),
              !path.contains("\n") else { throw CueError.blocked }
    }
    public static func validateParent(_ url: URL) throws {
        guard url.isFileURL, url.pathComponents.count > 1 else { throw CueError.invalid }
        guard !url.pathComponents.dropFirst(2).dropLast().contains(where: { $0.hasPrefix(".") || ["secrets","credentials","restricted","private","keychains"].contains($0.lowercased()) }) else { throw CueError.blocked }
        // Check the resolved parent as well as refusing a final symlink.
        let parent = url.deletingLastPathComponent().resolvingSymlinksInPath()
        guard !parent.pathComponents.dropFirst(2).contains(where:{
            $0.hasPrefix(".") || ["secrets","credentials","restricted","private","keychains"].contains($0.lowercased())
        }) else { throw CueError.blocked }
    }
    public static func load(_ url: URL) throws -> Document {
        try validate(url.lastPathComponent)
        try validateParent(url)
        let fd = open(url.path, O_RDONLY | O_NOFOLLOW | O_CLOEXEC | O_NONBLOCK)
        guard fd >= 0 else { throw CueError.invalid }
        let handle = FileHandle(fileDescriptor:fd,closeOnDealloc:true)
        defer { try? handle.close() }
        var metadata = stat()
        guard fstat(fd,&metadata) == 0, metadata.st_mode & S_IFMT == S_IFREG,
              metadata.st_nlink == 1 else { throw CueError.blocked }
        guard metadata.st_size <= 262_144 else { throw CueError.tooLarge }
        let data = try handle.read(upToCount:262_145) ?? Data()
        guard data.count <= 262_144, data.count == Int(metadata.st_size),
              let text = String(data:data,encoding:.utf8) else { throw CueError.invalid }
        let date = Date(timeIntervalSince1970: Double(metadata.st_mtimespec.tv_sec) + Double(metadata.st_mtimespec.tv_nsec)/1e9)
        return Document(key:url.path,origin:.obsidian,label:url.lastPathComponent,text:text,date:date,url:url)
    }
}

public struct GitHubSource: Sendable, Equatable {
    public let repo: String
    public let file: String
    public let ref: String
    public var key: String { "github/\(repo)/\(ref)/\(file)" }
    public init(repo: String, file: String, ref: String = "") throws {
        let valid = #"^[A-Za-z0-9][A-Za-z0-9._-]{0,99}/[A-Za-z0-9][A-Za-z0-9._-]{0,99}$"#
        guard repo.range(of:valid,options:.regularExpression) != nil, repo.utf8.count <= 201,
              file.range(of:#"^[A-Za-z0-9._ /-]{1,220}$"#,options:.regularExpression) != nil,
              ref.isEmpty || ref.range(of:#"^[0-9a-fA-F]{40}$"#,options:.regularExpression) != nil else { throw CueError.invalid }
        try NoteReader.validate(file)
        self.repo = repo
        self.file = file
        self.ref = ref
    }
    public func load(token: String? = nil, known: Document? = nil,
                     fetch: (URLRequest) async throws -> Data = Transport.read) async throws -> Document {
        struct Change: Decodable {
            struct Commit: Decodable {
                struct Author: Decodable { let date: Date }
                let committer: Author
            }
            let sha: String
            let commit: Commit
        }
        struct Content: Decodable {
            let type: String
            let encoding: String
            let content: String
            let path: String
            let size: Int
        }
        func request(_ endpoint: String, _ items: [URLQueryItem]) throws -> URLRequest {
            var url = URLComponents()
            url.scheme = "https"
            url.host = "api.github.com"
            url.path = "/repos/\(repo)/\(endpoint)"
            url.queryItems = items.isEmpty ? nil : items
            guard let u = url.url else { throw CueError.invalid }
            var r = URLRequest(url:u,timeoutInterval:10)
            r.httpMethod = "GET"
            r.setValue("Cue-macOS",forHTTPHeaderField:"User-Agent")
            r.setValue("application/vnd.github+json",forHTTPHeaderField:"Accept")
            if let token { r.setValue("Bearer \(token)",forHTTPHeaderField:"Authorization") }
            return r
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let change: Change
        if ref.isEmpty {
            let data = try await fetch(request("commits",[.init(name:"path",value:file),.init(name:"per_page",value:"1")]))
            guard let c = try decoder.decode([Change].self,from:data).first else { throw CueError.invalid }
            change = c
        } else {
            // The Git database endpoint avoids downloading a potentially large patch.
            struct Revision: Decodable {
                let sha: String
                let committer: Change.Commit.Author
            }
            let record = try decoder.decode(Revision.self,from:await fetch(request("git/commits/\(ref)",[])))
            change = Change(sha:record.sha,commit:.init(committer:record.committer))
        }
        try Task.checkCancellation()
        guard change.sha.range(of:#"^[a-f0-9]{40}$"#,options:.regularExpression) != nil,
              ref.isEmpty || change.sha == ref.lowercased() else { throw CueError.invalidResponse }
        // Metadata access is rechecked even when an unchanged, already
        // filtered file can be reused from this meeting's memory.
        if let known, known.key == key, known.origin == .github, known.revision == change.sha,
           known.date == change.commit.committer.date { return known }
        let data = try await fetch(request("contents/\(file)",[.init(name:"ref",value:change.sha)]))
        let record = try decoder.decode(Content.self,from:data)
        guard record.size <= 262_144 else { throw CueError.tooLarge }
        guard record.type == "file", record.encoding == "base64", record.path == file,
              let decoded = Data(base64Encoded:record.content,options:.ignoreUnknownCharacters), decoded.count == record.size,
              let content = String(data:decoded,encoding:.utf8) else { throw CueError.invalidResponse }
        let location = URL(string:"https://github.com/\(repo)/blob/\(change.sha)/")!.appendingPathComponent(file)
        return Document(key:key,origin:.github,label:"\(repo)/\(file)",text:content,
                        date:change.commit.committer.date,revision:change.sha,url:location)
    }
}
