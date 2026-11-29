import Foundation

public struct RecommenderEnvironment: Equatable, Sendable {
    public var isOnline: Bool
    public var aiConsent: Bool

    public init(isOnline: Bool = false, aiConsent: Bool = false) {
        self.isOnline = isOnline
        self.aiConsent = aiConsent
    }
}

public struct OutfitRequest: Sendable {
    public var candidates: Candidates
    public var context: DailyContext
    public var excluded: [Set<UUID>]
    public var lastWorn: [UUID: Date]

    public init(candidates: Candidates, context: DailyContext, excluded: [Set<UUID>] = [], lastWorn: [UUID: Date] = [:]) {
        self.candidates = candidates
        self.context = context
        self.excluded = excluded
        self.lastWorn = lastWorn
    }
}

public protocol Recommender: Plugin {
    func isAvailable(_ environment: RecommenderEnvironment) async -> Bool
    func recommend(_ request: OutfitRequest) async throws -> Outfit
}
