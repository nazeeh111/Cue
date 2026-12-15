import Foundation

public struct WorkReview {
    public let line: Int
    public let claims: [Claim]
}

extension Profile {
    public func reviewWork() -> [WorkReview] {
        statements.map { WorkReview(line:$0.line,claims:Grounding.parse($0,name:name)) }
    }
}

extension Claim {
    public var reviewLabel: String {
        let actor: String
        switch owner {
        case .personal: actor = "You"
        case .team: actor = "Team"
        case .other: actor = "Another speaker"
        case .unknown: actor = "No personal credit"
        }
        let timing: String
        switch stage {
        case .contribution: timing = "Work done"
        case .deniedContribution: timing = "Disputed credit"
        case .fact: timing = "Background or fact"
        case .plan: timing = "Plan"
        case .shipped: timing = "Reported release"
        case .withheld: timing = "Held or withdrawn"
        case .uncertain: timing = "Needs confirmation"
        }
        return actor+" · "+timing
    }
}
