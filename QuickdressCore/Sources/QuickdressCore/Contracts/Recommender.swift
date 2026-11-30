import Foundation

/// What the engine asks a recommender to choose from.
public struct OutfitRequest: Sendable {
    /// Items that passed the filters, per slot.
    public var candidates: Candidates
    /// The slots the outfit needs: top, bottom and shoes, plus outerwear when needed.
    public var requiredSlots: [Slot]
    public var context: DailyContext
    /// The warmth level (1 to 5) the weather calls for.
    public var targetWarmth: Int
    /// Combinations worn within the no-repeat period, or already shown today. Must not be returned.
    public var excluded: [Combination]
    /// When each item was last worn. Items that were never worn are missing.
    public var lastWorn: [UUID: Date]

    public init(
        candidates: Candidates,
        requiredSlots: [Slot],
        context: DailyContext,
        targetWarmth: Int,
        excluded: [Combination] = [],
        lastWorn: [UUID: Date] = [:]
    ) {
        self.candidates = candidates
        self.requiredSlots = requiredSlots
        self.context = context
        self.targetWarmth = targetWarmth
        self.excluded = excluded
        self.lastWorn = lastWorn
    }
}

/// What a recommender may check to decide whether it can answer.
public struct RecommenderEnvironment: Equatable, Sendable {
    public var isOnline: Bool
    public var aiConsent: Bool

    public init(isOnline: Bool, aiConsent: Bool) {
        self.isOnline = isOnline
        self.aiConsent = aiConsent
    }
}

/// Picks one outfit from the candidates (FR-05, NFR-08).
/// The engine tries recommenders from the highest priority down and checks every answer.
/// The rule-based recommender has the lowest priority and is always available.
public protocol Recommender: Plugin {
    func isAvailable(_ environment: RecommenderEnvironment) async -> Bool
    func recommend(_ request: OutfitRequest) async throws -> Outfit
}
