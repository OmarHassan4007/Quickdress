import Foundation
import QuickdressCore

/// Keeps items within one formality level of the formality calculated for the day.
public struct FormalityFilter: OutfitFilter {
    public let id = "filter.formality"
    public let priority = 30

    public init() {}

    public func apply(_ candidates: Candidates, context: DailyContext) -> Candidates {
        candidates.mapValues { items in
            items.filter { abs($0.formality - context.formality) <= 1 }
        }
    }
}
