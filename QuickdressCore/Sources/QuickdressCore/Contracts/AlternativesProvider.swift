import Foundation

/// Offers other items for one slot of an outfit, best first, keeping the rest as it is (FR-06).
/// Swaps are answered by one local provider and never by an AI recommender, so they are
/// instant and free. `RuleBasedRecommender` is the provider the app registers.
public protocol AlternativesProvider: Plugin {
    func alternatives(for slot: Slot, in outfit: Outfit, request: OutfitRequest) -> [ClothingItem]
}
