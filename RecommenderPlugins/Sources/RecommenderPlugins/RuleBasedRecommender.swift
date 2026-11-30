import Foundation
import QuickdressCore

public enum RecommenderError: Error, Equatable, Sendable {
    /// A slot the outfit needs has no candidates.
    case emptySlot(Slot)
    /// Every possible combination is in `OutfitRequest.excluded`.
    case everyCombinationExcluded
}

/// The recommender that always answers, with no network (FR-05 to FR-07, NFR-03, NFR-05).
///
/// It scores each candidate on its own, keeps the best five per slot, and then scores every
/// combination of those (Design Specification, section 2.2). The numbers are in
/// `ScoringWeights` and the colour pairs in `ColourTable`.
public struct RuleBasedRecommender: Recommender, Sendable {
    public let id = "recommender.rules"
    /// The lowest priority: the engine asks it last.
    public let priority = 0
    public let weights: ScoringWeights
    public let colourTable: ColourTable
    private let calendar: Calendar

    public init(weights: ScoringWeights = .starting, colourTable: ColourTable = .standard, calendar: Calendar = .current) {
        self.weights = weights
        self.colourTable = colourTable
        self.calendar = calendar
    }

    /// Always true, so the app can produce an outfit offline and without AI consent.
    public func isAvailable(_ environment: RecommenderEnvironment) async -> Bool {
        true
    }

    public func recommend(_ request: OutfitRequest) async throws -> Outfit {
        try bestOutfit(for: request)
    }

    // MARK: - Producing an outfit

    /// The highest-scoring combination that is not excluded. Ties go to the fresher combination.
    public func bestOutfit(for request: OutfitRequest) throws -> Outfit {
        let slots = Self.unique(request.requiredSlots)
        var ranked: [[Scored]] = []
        for slot in slots {
            let items = rank(request.candidates[slot] ?? [], request: request)
            guard !items.isEmpty else { throw RecommenderError.emptySlot(slot) }
            ranked.append(items)
        }

        // Normally the shortlist is enough. If every combination in it was worn recently,
        // widen it until one is left, so the user still gets an outfit when one exists.
        var size = max(1, weights.shortlistSize)
        while true {
            let shortlists = ranked.map { Array($0.prefix(size)) }
            if let winner = best(of: shortlists, excluding: Set(request.excluded)) {
                var pieces: [Slot: UUID] = [:]
                for (slot, scored) in zip(slots, winner) {
                    pieces[slot] = scored.item.id
                }
                return Outfit(date: request.context.date, pieces: pieces)
            }
            let longest = ranked.map(\.count).max() ?? 0
            guard size < longest else { throw RecommenderError.everyCombinationExcluded }
            size = min(longest, size * 2)
        }
    }

    /// Other items for one slot, best first, keeping the rest of the outfit as it is (FR-06).
    ///
    /// Swaps never ask any other recommender, so they are instant and free. The items in
    /// `outfit` are looked up by ID in `request.candidates`. An item that is not there is left
    /// out of the colour score. A swap that would give an excluded combination is not offered.
    public func alternatives(for slot: Slot, in outfit: Outfit, request: OutfitRequest) -> [ClothingItem] {
        let byID = Dictionary(
            request.candidates.values.joined().map { ($0.id, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        let current = outfit.pieces[slot]
        let others = outfit.pieces
            .filter { $0.key != slot }
            .compactMap { byID[$0.value] }
            .map { scored($0, request: request) }
        let otherIDs = Set(outfit.pieces.filter { $0.key != slot }.values)
        let excluded = Set(request.excluded)

        let options = rank(request.candidates[slot] ?? [], request: request)
            .filter { $0.item.id != current }
            .filter { !excluded.contains(otherIDs.union([$0.item.id])) }
            .map { option in (option: option, score: combinationScore(others + [option])) }
            .sorted { lhs, rhs in
                if abs(lhs.score - rhs.score) > Self.epsilon { return lhs.score > rhs.score }
                return Self.isRankedHigher(lhs.option, rhs.option)
            }
        return options.prefix(max(0, weights.alternativesCount)).map(\.option.item)
    }

    // MARK: - Scores

    /// Warmth fit, formality fit, comfort and freshness, weighted. 1 is a perfect item.
    public func score(_ item: ClothingItem, targetWarmth: Int, formality: Int, lastWorn: Date?, on date: Date) -> Double {
        weights.warmth * fit(item.warmth, target: targetWarmth)
            + weights.formality * fit(item.formality, target: formality)
            + weights.comfort * Double(item.comfort) / 5
            + weights.freshness * freshness(lastWorn: lastWorn, on: date)
    }

    /// Days since the item was last worn, capped at 14 and divided by 14. Never worn is 1.
    public func freshness(lastWorn: Date?, on date: Date) -> Double {
        guard let lastWorn else { return 1 }
        let cap = max(1, weights.freshnessCapDays)
        let days = calendar.dateComponents(
            [.day],
            from: calendar.startOfDay(for: lastWorn),
            to: calendar.startOfDay(for: date)
        ).day ?? cap
        return Double(min(max(days, 0), cap)) / Double(cap)
    }

    /// The average colour-table score over every pair of pieces. One piece or none scores 1.
    public func colourScore(_ items: [ClothingItem]) -> Double {
        guard items.count > 1 else { return 1 }
        var total = 0.0
        var pairs = 0
        for first in 0..<items.count {
            for second in (first + 1)..<items.count {
                total += colourTable.score(items[first].colour, items[second].colour)
                pairs += 1
            }
        }
        return total / Double(pairs)
    }

    /// The average item score and the colour score, weighted.
    public func combinationScore(_ items: [ClothingItem], request: OutfitRequest) -> Double {
        combinationScore(items.map { scored($0, request: request) })
    }

    /// 1 minus the gap between the levels, divided by 4. Levels run from 1 to 5.
    func fit(_ value: Int, target: Int) -> Double {
        max(0, 1 - Double(abs(value - target)) / 4)
    }

    // MARK: - Internals

    private static let epsilon = 1e-9

    private struct Scored {
        let item: ClothingItem
        let score: Double
        let freshness: Double
    }

    private func scored(_ item: ClothingItem, request: OutfitRequest) -> Scored {
        let lastWorn = request.lastWorn[item.id]
        let date = request.context.date
        return Scored(
            item: item,
            score: score(item, targetWarmth: request.targetWarmth, formality: request.context.formality, lastWorn: lastWorn, on: date),
            freshness: freshness(lastWorn: lastWorn, on: date)
        )
    }

    private func combinationScore(_ pieces: [Scored]) -> Double {
        guard !pieces.isEmpty else { return 0 }
        let average = pieces.map(\.score).reduce(0, +) / Double(pieces.count)
        return weights.itemAverage * average + weights.colour * colourScore(pieces.map(\.item))
    }

    /// Best first. Ties go to the fresher item, then to a fixed order so results are repeatable.
    private func rank(_ items: [ClothingItem], request: OutfitRequest) -> [Scored] {
        items.map { scored($0, request: request) }.sorted(by: Self.isRankedHigher)
    }

    private static func isRankedHigher(_ lhs: Scored, _ rhs: Scored) -> Bool {
        if abs(lhs.score - rhs.score) > epsilon { return lhs.score > rhs.score }
        if abs(lhs.freshness - rhs.freshness) > epsilon { return lhs.freshness > rhs.freshness }
        return lhs.item.id.uuidString < rhs.item.id.uuidString
    }

    /// Tries every combination of one item per list and keeps the best one that is not excluded.
    private func best(of lists: [[Scored]], excluding excluded: Set<Combination>) -> [Scored]? {
        var best: (score: Double, freshness: Double, pieces: [Scored])?
        var current: [Scored] = []
        current.reserveCapacity(lists.count)

        func walk(_ depth: Int) {
            if depth == lists.count {
                guard !excluded.contains(Set(current.map(\.item.id))) else { return }
                let score = combinationScore(current)
                let freshness = current.map(\.freshness).reduce(0, +) / Double(max(1, current.count))
                if let leader = best {
                    let higher = score > leader.score + Self.epsilon
                    let tiedButFresher = abs(score - leader.score) <= Self.epsilon && freshness > leader.freshness + Self.epsilon
                    guard higher || tiedButFresher else { return }
                }
                best = (score, freshness, current)
                return
            }
            for option in lists[depth] {
                current.append(option)
                walk(depth + 1)
                current.removeLast()
            }
        }

        walk(0)
        return best?.pieces
    }

    private static func unique(_ slots: [Slot]) -> [Slot] {
        var seen: Set<Slot> = []
        return slots.filter { seen.insert($0).inserted }
    }
}
