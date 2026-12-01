import Foundation
import QuickdressCore

/// Keeps clothing items that are suitable for the season in the daily context.
public struct SeasonFilter: OutfitFilter {
    public let id = "filter.season"
    public let priority = 10

    public init() {}

    public func apply(_ candidates: Candidates, context: DailyContext) -> Candidates {
        candidates.mapValues { items in
            items.filter { $0.seasons.contains(context.season) }
        }
    }
}
