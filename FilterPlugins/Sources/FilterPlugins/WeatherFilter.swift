import Foundation
import QuickdressCore

/// Keeps tops, bottoms and outerwear within one warmth level of the day's target.
public struct WeatherFilter: OutfitFilter {
    public let id = "filter.weather"
    public let priority = 20

    public init() {}

    public func apply(_ candidates: Candidates, context: DailyContext) -> Candidates {
        let targetWarmth = context.targetWarmth
        var result: Candidates = [:]

        for (slot, items) in candidates {
            guard slot == .top || slot == .bottom || slot == .outerwear else {
                result[slot] = items
                continue
            }
            result[slot] = items.filter { abs($0.warmth - targetWarmth) <= 1 }
        }

        return result
    }
}
