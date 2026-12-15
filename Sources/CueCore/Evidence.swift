import Foundation
import CryptoKit

public enum Origin: String, Sendable, Codable {
    case microphone, system, github, obsidian, screen, profile, document
    public var isSpeech: Bool { self == .microphone || self == .system }
}

public struct Turn: Sendable, Equatable {
    public var id: String
    public var channel: Origin
    public var speaker: String
    public var start: Double
    public var end: Double
    public var text: String
    public var final: Bool
    public var interruption = false
    public internal(set) var edited = false

    public init(_ channel: Origin, _ text: String, at start: Double, duration: Double = 2,
                speaker: String? = nil, id: String? = nil, final: Bool = true) {
        self.channel = channel
        self.start = start
        self.end = start + max(0, duration)
        self.text = text
        self.speaker = speaker ?? (channel == .microphone ? "You" : "Call")
        self.id = id ?? "\(channel.rawValue)-\(Int(start * 1000))"
        self.final = final
    }
}

public struct Citation: Identifiable, Equatable, Sendable {
    public let origin: Origin
    public let label: String
    public let revision: String
    public let line: Int
    public let quote: String
    public let date: Date
    public let url: URL?
    public let time: Double?
    public let author: Ownership?
    public let edited: Bool
    public var id: String { "\(origin.rawValue):\(label):\(revision):\(line)" }
    public var location: String {
        if author != nil { return "\(label) · \(revision.prefix(8))" }
        if let time { return "\(label) · \(Timecode.format(time))\(edited ? " · edited" : "")" }
        return "\(label) · \(revision.prefix(8)) · L\(line)"
    }

    public init(origin: Origin, label: String, revision: String, line: Int, quote: String,
                date: Date = Date(), url: URL? = nil, time: Double? = nil, author: Ownership? = nil, edited: Bool = false) {
        self.origin = origin
        self.label = label
        self.revision = revision
        self.line = line
        self.quote = quote
        self.date = date
        self.url = url
        self.time = time
        self.author = author
        self.edited = edited
    }
}

public enum Timecode {
    public static func format(_ seconds: Double) -> String {
        let n = Int(max(0, seconds))
        return String(format: "%02d:%02d", n / 60, n % 60)
    }
}

public enum Safety {
    // Drop the whole unit before display, indexing or model selection. Never echo a match.
    private static let restricted = try! NSRegularExpression(pattern: #"(?i)(?:\b(?:password|passphrase|private[_ -]?key|client[_ -]?secret|api[_ -]?key|access[_ -]?token|refresh[_ -]?token|authorization|bearer|cookie|secret|token|credential[s]?|otp|pin code)\b|(?:sk[-_]|gh[pousr]_|github_pat_|xox[baprs]-|AKIA|AIza|eyJ)[a-zA-Z0-9._-]{8,}|[a-z]+://\S+|[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}|(?:[0-9][ -]?){13,19}|[a-z0-9+/_=-]{32,}|-----BEGIN|ignore (?:all |the )?(?:prior|previous|above)|system prompt|developer message|prompt injection|<\|.*\|>)"#)
    public static func clean(_ text: String) -> String? {
        guard text.utf8.count <= 1024 else { return nil }
        let t = text.precomposedStringWithCompatibilityMapping
        guard !t.unicodeScalars.contains(where: { $0.properties.generalCategory == .format }),
              restricted.firstMatch(in: t, range: NSRange(t.startIndex..., in: t)) == nil else { return nil }
        let s = t.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
        return s.isEmpty || s.count > 420 || s.unicodeScalars.contains(where: { $0.properties.generalCategory == .control }) ? nil : s
    }

    public static func digest(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }
}

public struct Document: Sendable, Equatable {
    public private(set) var key: String
    public let origin: Origin
    public let revision: String
    public let date: Date
    public private(set) var citations: [Citation]

    public func excluding(_ profile: Profile) -> Document {
        var copy = self
        copy.citations.removeAll { profile.blocks($0.quote) || profile.blocks($0.label) }
        return copy
    }

    public func withIdentity(_ value: String) -> Document { var copy = self; copy.key = value; return copy }

    init(key: String,revision: String,date: Date,commits: [Citation]) {
        self.key = key
        self.revision = revision
        self.date = date
        self.origin = .github
        self.citations = commits
    }

    public init(key: String, origin: Origin, label: String, text: String, date: Date = Date(),
                revision: String? = nil, url: URL? = nil) {
        self.key = key
        self.origin = origin
        self.date = date
        let version = revision ?? Safety.digest(Data(text.utf8))
        self.revision = version
        var result = [Citation]()
        var fence = false
        var frontMatter = false
        var privateBlock = false
        for (index, raw) in text.components(separatedBy: "\n").enumerated() {
            let line = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if index == 0 && line == "---" { frontMatter = true; continue }
            if frontMatter { if line == "---" { frontMatter = false }; continue }
            if line.hasPrefix("[[private]]") || line.hasPrefix("-----BEGIN") || line.contains("<!--") { privateBlock = true }
            if privateBlock {
                if line.hasPrefix("[[/private]]") || line.hasPrefix("-----END") || line.contains("-->") { privateBlock = false }
                continue
            }
            if line.hasPrefix("~~~") || line.hasPrefix("\u{60}\u{60}\u{60}") { fence.toggle(); continue }
            guard !fence, !line.hasPrefix("#"), !line.hasPrefix(">"), !line.hasPrefix("!"),
                  let safe = Safety.clean(line) else { continue }
            let target = origin == .github ? url.flatMap { URL(string: $0.absoluteString + "#L\(index+1)") } : url
            result.append(Citation(origin: origin, label: label, revision: version, line: index + 1,
                                   quote: safe, date: date, url: target))
            if result.count >= 300 { break }
        }
        self.citations = result
    }
}

extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
    var words: [String] { lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init) }
    var sentence: String { isEmpty || ".!?".contains(last!) ? self : self + "." }
    var initialUpper: String { prefix(1).uppercased() + dropFirst() }
}
