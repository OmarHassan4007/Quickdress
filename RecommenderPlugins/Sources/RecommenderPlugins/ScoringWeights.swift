import Foundation

public struct ScoringWeights: Equatable, Sendable {
    public var warmth: Double
    public var formality: Double
    public var comfort: Double
    public var freshness: Double
    public var itemAverage: Double
    public var colour: Double
    public var shortlistSize: Int
    public var freshnessCapDays: Int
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
