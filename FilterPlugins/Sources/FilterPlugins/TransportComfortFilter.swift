import Foundation
import QuickdressCore

/// Applies the comfort rules for the user's transport mode and comfort priority.
public struct TransportComfortFilter: OutfitFilter {
    public let id = "filter.transport-comfort"
    public let priority = 40

    public init() {}

    public func apply(_ candidates: Candidates, context: DailyContext) -> Candidates {
        let needsComfortableShoes =
            context.filters.transport == .walking ||
            context.filters.transport == .publicTransport
        let highComfortPriority = context.filters.comfortPriority == .high

        var result: Candidates = [:]
        for (slot, items) in candidates {
            result[slot] = items.filter { item in
                if highComfortPriority && item.comfort < 3 {
                    return false
                }
                if slot == .shoes && needsComfortableShoes && item.comfort < 3 {
                    return false
                }
                return true
            }
        }
        return result
    }
}
