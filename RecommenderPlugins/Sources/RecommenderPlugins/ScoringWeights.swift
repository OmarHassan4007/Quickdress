import Foundation

/// Every number the rule-based recommender scores with, in one place
/// (Design Specification, section 2.2).
///
/// Item score = warmth × warmth fit + formality × formality fit
///            + comfort × (comfort ÷ 5) + freshness × freshness
///
/// Combination score = itemAverage × the average item score + colour × the colour score
///
/// These are the starting values. The team changes them only once, after the Sprint 2
/// usability test, based on which outfits the testers rejected.
public struct ScoringWeights: Equatable, Sendable {
    /// Weight of how close an item's warmth is to the warmth the weather calls for.
    public var warmth: Double
    /// Weight of how close an item's formality is to the day's formality.
    public var formality: Double
    /// Weight of the item's comfort level divided by 5.
    public var comfort: Double
    /// Weight of how long ago the item was last worn.
    public var freshness: Double
    /// Weight of the average item score in a combination's score.
    public var itemAverage: Double
    /// Weight of the colour score in a combination's score.
    public var colour: Double
    /// How many of the best items in each slot are combined. Five in each of four slots
    /// is at most 625 combinations, however large the wardrobe is (NFR-05).
    public var shortlistSize: Int
    /// An item worn this many days ago or longer is fully fresh.
    public var freshnessCapDays: Int
    /// How many items a swap offers for one slot (FR-06).
    public var alternativesCount: Int

    public init(
        warmth: Double,
        formality: Double,
        comfort: Double,
        freshness: Double,
        itemAverage: Double,
        colour: Double,
        shortlistSize: Int,
        freshnessCapDays: Int,
        alternativesCount: Int
    ) {
        self.warmth = warmth
        self.formality = formality
        self.comfort = comfort
        self.freshness = freshness
        self.itemAverage = itemAverage
        self.colour = colour
        self.shortlistSize = shortlistSize
        self.freshnessCapDays = freshnessCapDays
        self.alternativesCount = alternativesCount
    }

    /// The values in the Design Specification.
    public static let starting = ScoringWeights(
        warmth: 0.4,
        formality: 0.3,
        comfort: 0.2,
        freshness: 0.1,
        itemAverage: 0.7,
        colour: 0.3,
        shortlistSize: 5,
        freshnessCapDays: 14,
        alternativesCount: 3
    )
}
