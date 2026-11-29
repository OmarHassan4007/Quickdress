import Foundation
import QuickdressCore

public enum RecommenderError: Error, Equatable {
    case emptySlot(Slot)
    case everyCombinationExcluded
}

public struct RuleBasedRecommender: Recommender, Sendable {
    public let id = "recommender.rules"
    public let priority = 0
    public let weights: ScoringWeights
    public let colourTable: ColourTable
    private let calendar: Calendar

    public init(weights: ScoringWeights = .starting, colourTable: ColourTable = .standard, calendar: Calendar = .current) {
        self.weights = weights
        self.colourTable = colourTable
        self.calendar = calendar
    }

    public func isAvailable(_ environment: RecommenderEnvironment) async -> Bool {
        true
    }

    public func recommend(_ request: OutfitRequest) async throws -> Outfit {
        try bestOutfit(for: request)
    }

    public func bestOutfit(for request: OutfitRequest) throws -> Outfit {
        let slots = Self.outfitSlots(in: request.candidates)
        var shortlists: [[Scored]] = []
        for slot in slots {
            let ranked = rank(request.candidates[slot] ?? [], request: request)
            guard !ranked.isEmpty else { throw RecommenderError.emptySlot(slot) }
            shortlists.append(Array(ranked.prefix(max(1, weights.shortlistSize))))
        }

        var best: (score: Double, freshness: Double, pieces: [Scored])?
        forEachCombination(of: shortlists) { pieces in
            let ids = Set(pieces.map(\.item.id))
            guard !request.excluded.contains(ids) else { return }
            let score = combinationScore(pieces)
            let freshness = pieces.map(\.freshness).reduce(0, +) / Double(pieces.count)
            if let current = best {
                let better = score > current.score + 1e-9
                let tieButFresher = abs(score - current.score) <= 1e-9 && freshness > current.freshness + 1e-9
                guard better || tieButFresher else { return }
            }
            best = (score, freshness, pieces)
        }

        guard let winner = best else { throw RecommenderError.everyCombinationExcluded }
        var pieces: [Slot: ClothingItem] = [:]
        for (slot, scored) in zip(slots, winner.pieces) {
            pieces[slot] = scored.item
        }
        return Outfit(date: request.context.date, pieces: pieces, recommenderID: id)
    }

    public func alternatives(for slot: Slot, in outfit: Outfit, request: OutfitRequest) -> [ClothingItem] {
        guard let current = outfit.pieces[slot] else { return [] }
        let others = outfit.pieces
            .filter { $0.key != slot }
            .map { Scored(item: $0.value, score: score($0.value, request: request), freshness: freshness(of: $0.value, request: request)) }
        let options = rank(request.candidates[slot] ?? [], request: request)
            .filter { $0.item.id != current.id }
            .map { option in (option, combinationScore(others + [option])) }
            .sorted { lhs, rhs in
                if abs(lhs.1 - rhs.1) > 1e-9 { return lhs.1 > rhs.1 }
                return lhs.0.freshness > rhs.0.freshness
            }
        return options.prefix(max(0, weights.alternativesCount)).map { $0.0.item }
    }

    public func score(_ item: ClothingItem, context: DailyContext, lastWorn: Date?) -> Double {
        let warmthFit = fit(item.warmth, target: context.targetWarmth)
        let formalityFit = fit(item.formality, target: context.formality)
        let comfort = Double(item.comfort) / 5
        let fresh = freshness(lastWorn: lastWorn, on: context.date)
        return weights.warmth * warmthFit
            + weights.formality * formalityFit
            + weights.comfort * comfort
            + weights.freshness * fresh
    }

    public func freshness(lastWorn: Date?, on date: Date) -> Double {
        guard let lastWorn else { return 1 }
        let cap = max(1, weights.freshnessCapDays)
        let from = calendar.startOfDay(for: lastWorn)
        let to = calendar.startOfDay(for: date)
        let days = calendar.dateComponents([.day], from: from, to: to).day ?? cap
        return Double(min(max(days, 0), cap)) / Double(cap)
    }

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

    public func combinationScore(_ items: [ClothingItem], request: OutfitRequest) -> Double {
        combinationScore(items.map { Scored(item: $0, score: score($0, request: request), freshness: freshness(of: $0, request: request)) })
    }

    static func outfitSlots(in candidates: Candidates) -> [Slot] {
        QuickdressCore.Category.allCases.filter { $0 != .accessory && candidates[$0] != nil }
    }

    private struct Scored {
        let item: ClothingItem
        let score: Double
        let freshness: Double
    }

    private func combinationScore(_ pieces: [Scored]) -> Double {
        guard !pieces.isEmpty else { return 0 }
        let average = pieces.map(\.score).reduce(0, +) / Double(pieces.count)
        return weights.itemAverage * average + weights.colour * colourScore(pieces.map(\.item))
    }

    private func score(_ item: ClothingItem, request: OutfitRequest) -> Double {
        score(item, context: request.context, lastWorn: request.lastWorn[item.id])
    }

    private func freshness(of item: ClothingItem, request: OutfitRequest) -> Double {
        freshness(lastWorn: request.lastWorn[item.id], on: request.context.date)
    }

    private func rank(_ items: [ClothingItem], request: OutfitRequest) -> [Scored] {
        items
            .map { Scored(item: $0, score: score($0, request: request), freshness: freshness(of: $0, request: request)) }
            .sorted { lhs, rhs in
                if abs(lhs.score - rhs.score) > 1e-9 { return lhs.score > rhs.score }
                if abs(lhs.freshness - rhs.freshness) > 1e-9 { return lhs.freshness > rhs.freshness }
                return lhs.item.id.uuidString < rhs.item.id.uuidString
            }
    }

    private func fit(_ value: Int, target: Int) -> Double {
        max(0, 1 - Double(abs(value - target)) / 4)
    }

    private func forEachCombination(of lists: [[Scored]], _ body: ([Scored]) -> Void) {
        var current: [Scored] = []
        current.reserveCapacity(lists.count)
        func walk(_ depth: Int) {
            if depth == lists.count {
                body(current)
                return
            }
            for option in lists[depth] {
                current.append(option)
                walk(depth + 1)
                current.removeLast()
            }
        }
        walk(0)
    }
}
