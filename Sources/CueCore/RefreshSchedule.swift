import Foundation

/// A public IP normally has 60 unauthenticated GitHub requests per hour.
/// Share 48 automatic metadata checks among moving public selections.
/// Changed contents, manual checks and other clients can consume more.
public enum RefreshSchedule: Equatable, Sendable {
    case file
    case git(fixed:Bool,authenticated:Bool)
    public func interval(publicCount: Int) -> Int? {
        switch self {
        case .file: return 5
        case .git(true,_): return nil
        case .git(false,true): return 60
        case .git(false,false): return 75 * min(8,max(1,publicCount))
        }
    }
    public static func pauseAfter(_ failure: Error) -> Bool {
        guard let error = failure as? CueError else { return false }
        return [.limit,.credentials,.keychain,.blocked].contains(error)
    }
}
