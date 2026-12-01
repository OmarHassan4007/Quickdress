import Foundation
import QuickdressCore

/// Lets the Today screen use the real `OutfitEngine` in place of `StandInOutfitEngine`.
/// The screen only knows `TodayEngine`, so it does not change (NFR-08).
extension OutfitEngine: TodayEngine {
    func today() async throws -> DayPlan {
        let plan = try await dayPlan { try await self.todaysOutfit() }
        LaunchSignpost.end()
        return plan
    }

    func newOutfit() async throws -> DayPlan {
        try await dayPlan { try await self.anotherOutfit() }
    }

    func regenerate() async throws -> DayPlan {
        try await dayPlan { try await self.regeneratedOutfit() }
    }

    // `alternatives(for:)` already matches the protocol.

    func swap(_ slot: Slot, to item: ClothingItem) async throws -> DayPlan {
        try await dayPlan { try await self.replace(slot, with: item) }
    }

    func markWorn() async throws -> DayPlan {
        try await dayPlan { try await self.wearCurrentOutfit() }
    }

    private func dayPlan(_ work: () async throws -> OutfitPlan) async throws -> DayPlan {
        do {
            let plan = try await work()
            return DayPlan(outfit: plan.outfit, pieces: plan.pieces, context: plan.context, isWorn: plan.isWorn, degraded: plan.degraded)
        } catch OutfitEngineError.missing(let slots) {
            throw TodayEngineError.missing(slots)
        } catch OutfitEngineError.noOutfit {
            throw TodayEngineError.noOutfit
        }
    }
}
