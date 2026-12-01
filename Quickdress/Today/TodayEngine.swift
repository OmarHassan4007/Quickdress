import Foundation
import QuickdressCore

/// Today's outfit and everything the Today screen shows about it.
struct DayPlan: Equatable {
    var outfit: Outfit
    /// The item in each slot of `outfit`.
    var pieces: [Slot: ClothingItem]
    /// The weather, events and filters the outfit was chosen for.
    var context: DailyContext
    /// True once the user has tapped Wear this today (FR-09).
    var isWorn: Bool
    /// The context sources that failed or were unavailable, so the ticket can say which (NFR-03, NFR-07).
    var degraded: Set<ContextFacet> = []
}

enum TodayEngineError: Error, Equatable {
    /// The wardrobe has nothing for these slots, so no outfit can be made yet.
    case missing([Slot])
    /// There is no outfit to swap a piece in or to mark as worn.
    case noOutfit
}

/// What the Today screen needs from the outfit engine (FR-05 to FR-09).
///
/// The real `OutfitEngine` (part A, week 2) adopts this with an extension in the app, so the
/// screen does not change when it arrives. Until then `StandInOutfitEngine` answers.
@MainActor
protocol TodayEngine: AnyObject {
    /// Today's outfit: the one already chosen today, or a new one (FR-05).
    func today() async throws -> DayPlan
    /// A different whole outfit, not one already shown today (FR-07).
    func newOutfit() async throws -> DayPlan
    /// Chooses today's outfit again from scratch, after the daily filters changed (FR-10).
    func regenerate() async throws -> DayPlan
    /// Other items for one slot, best first, keeping the rest of the outfit (FR-06).
    func alternatives(for slot: Slot) async throws -> [ClothingItem]
    /// Puts `item` in `slot` and returns the changed outfit (FR-06).
    func swap(_ slot: Slot, to item: ClothingItem) async throws -> DayPlan
    /// Logs today's outfit as worn (FR-09).
    func markWorn() async throws -> DayPlan
}
