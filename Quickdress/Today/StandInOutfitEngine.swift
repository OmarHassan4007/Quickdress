import Foundation
import QuickdressCore
import RecommenderPlugins

/// Stands in for the real `OutfitEngine` (part A, week 2) so the Today screen works now.
///
/// It gets the day's weather and calendar events from `ContextBuilder` (whatever context
/// sources are registered), uses the real rule-based recommender, logs worn outfits through the item store,
/// and reads the filters and no-repeat period from the preferences store. It skips the filter
/// plug-ins (part D): every item is a candidate, and only the weather and the formality (from
/// the calendar or the override) change the scores. Today's outfit is kept in memory only. Delete this file once `OutfitEngine`
/// adopts `TodayEngine`.
@MainActor
final class StandInOutfitEngine: TodayEngine {
    private let manager: WardrobeManager
    private let items: any ItemStore
    private let preferences: any PreferencesStore
    private let contextBuilder: ContextBuilder
    private let bus: EventBus
    private let recommender: RuleBasedRecommender
    private let calendar: Calendar
    private let now: () -> Date

    private var current: Outfit?
    /// Combinations already shown today, so New outfit never repeats one.
    private var shownToday: [Combination] = []
    private var day: Date?
    /// Today's weather and events, fetched once a day. The filters are laid over it fresh each
    /// time (`context()`), so changing them never fetches the weather again.
    private var fetched: DailyContext?
    /// The facets `ContextBuilder` reported as degraded while building `fetched`.
    private var degraded: Set<ContextFacet> = []

    init(
        manager: WardrobeManager,
        items: any ItemStore,
        preferences: any PreferencesStore,
        contextBuilder: ContextBuilder,
        bus: EventBus,
        recommender: RuleBasedRecommender = RuleBasedRecommender(),
        calendar: Calendar = .current,
        now: @escaping () -> Date = { Date() }
    ) {
        self.manager = manager
        self.items = items
        self.preferences = preferences
        self.contextBuilder = contextBuilder
        self.bus = bus
        self.recommender = recommender
        self.calendar = calendar
        self.now = now
        bus.subscribe { [weak self] event in
            if case .contextDegraded(let facet) = event {
                self?.degraded.insert(facet)
            }
        }
    }

    func today() async throws -> DayPlan {
        startNewDayIfNeeded()
        let hadToFallBack = fetched?.isDegraded ?? true
        if hadToFallBack {
            // First load of the day, or the sources failed last time (offline, or the location
            // prompt was still open): ask them again.
            await fetchContext()
        }
        let wardrobe = try manager.allItems()
        // Keep today's outfit unless a piece was deleted, or fresh weather now calls for a coat
        // (or no longer does). A worn outfit is always kept.
        if let current, isStillValid(current, in: wardrobe) {
            let sameSlots = current.pieces.keys.sorted(by: Self.slotOrder) == slots(for: wardrobe)
            if try sameSlots || isWorn(current) {
                return try plan(for: current, wardrobe: wardrobe)
            }
        }
        return try generate(from: wardrobe)
    }

    func newOutfit() async throws -> DayPlan {
        startNewDayIfNeeded()
        if fetched == nil {
            await fetchContext()
        }
        let wardrobe = try manager.allItems()
        do {
            return try generate(from: wardrobe)
        } catch RecommenderError.everyCombinationExcluded {
            // Every combination has been shown today. Start the day's list again rather than
            // leave the user with nothing; the wear log still rules out worn outfits.
            shownToday = []
            return try generate(from: wardrobe)
        }
    }

    func regenerate() async throws -> DayPlan {
        startNewDayIfNeeded()
        if fetched == nil {
            await fetchContext()
        }
        current = nil
        shownToday = []
        return try generate(from: try manager.allItems())
    }

    func alternatives(for slot: Slot) async throws -> [ClothingItem] {
        guard let current else { throw TodayEngineError.noOutfit }
        let wardrobe = try manager.allItems()
        let request = try makeRequest(from: wardrobe, slots: Array(current.pieces.keys), excludingShown: false)
        return recommender.alternatives(for: slot, in: current, request: request)
    }

    func swap(_ slot: Slot, to item: ClothingItem) async throws -> DayPlan {
        guard var outfit = current else { throw TodayEngineError.noOutfit }
        outfit.pieces[slot] = item.id
        current = outfit
        shownToday.append(outfit.combination)
        return try plan(for: outfit, wardrobe: try manager.allItems())
    }

    func markWorn() async throws -> DayPlan {
        guard let current else { throw TodayEngineError.noOutfit }
        let wardrobe = try manager.allItems()
        if try !isWorn(current) {
            try items.logWorn(current, on: now())
            bus.publish(.outfitWorn(id: current.id))
        }
        return try plan(for: current, wardrobe: wardrobe)
    }

    // MARK: - Internals

    private func fetchContext() async {
        degraded = []
        fetched = await contextBuilder.buildContext(for: now())
    }

    private static func slotOrder(_ lhs: Slot, _ rhs: Slot) -> Bool {
        (Slot.allCases.firstIndex(of: lhs) ?? 0) < (Slot.allCases.firstIndex(of: rhs) ?? 0)
    }

    /// Top, bottom and shoes, plus outerwear when the weather calls for it and the wardrobe has
    /// some. A missing coat never stops the outfit (Design Specification, section 2.2).
    private func slots(for wardrobe: [ClothingItem]) -> [Slot] {
        var slots: [Slot] = [.top, .bottom, .shoes]
        if context().needsOuterwear, wardrobe.contains(where: { $0.category == .outerwear }) {
            slots.append(.outerwear)
        }
        return slots.sorted(by: Self.slotOrder)
    }

    private func generate(from wardrobe: [ClothingItem]) throws -> DayPlan {
        let slots = slots(for: wardrobe)
        let missing = slots.filter { slot in !wardrobe.contains { $0.category == slot } }
        guard missing.isEmpty else { throw TodayEngineError.missing(missing) }

        let request = try makeRequest(from: wardrobe, slots: slots, excludingShown: true)
        let outfit = try recommender.bestOutfit(for: request)
        current = outfit
        shownToday.append(outfit.combination)
        bus.publish(.outfitGenerated(id: outfit.id))
        return try plan(for: outfit, wardrobe: wardrobe)
    }

    /// Today's fetched weather and events with the current filters and the formality they give.
    private func context() -> DailyContext {
        var context = fetched ?? DailyContext(date: now())
        context.filters = preferences.filters
        context.formality = ContextBuilder.formality(of: context.events, filters: context.filters)
        return context
    }

    private var noRepeatDays: Int {
        min(max(preferences.noRepeatDays, 0), 30)
    }

    private func makeRequest(from wardrobe: [ClothingItem], slots: [Slot], excludingShown: Bool) throws -> OutfitRequest {
        let context = context()
        let today = calendar.startOfDay(for: now())
        let since = calendar.date(byAdding: .day, value: -max(noRepeatDays, 14), to: today) ?? today
        let log = try items.fetchWearLog(since: since)

        let noRepeatStart = calendar.date(byAdding: .day, value: -noRepeatDays, to: today) ?? today
        var excluded = log.filter { $0.date >= noRepeatStart }.map(\.combination)
        if excludingShown {
            excluded += shownToday
        }

        var lastWorn: [UUID: Date] = [:]
        for record in log {
            for id in record.combination {
                lastWorn[id] = max(lastWorn[id] ?? record.date, record.date)
            }
        }

        let wanted = Set(slots)
        let candidates = Dictionary(grouping: wardrobe.filter { wanted.contains($0.category) }, by: \.category)
        return OutfitRequest(
            candidates: candidates,
            requiredSlots: slots,
            context: context,
            targetWarmth: context.targetWarmth,
            excluded: excluded,
            lastWorn: lastWorn
        )
    }

    private func plan(for outfit: Outfit, wardrobe: [ClothingItem]) throws -> DayPlan {
        let byID = Dictionary(wardrobe.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let pieces = outfit.pieces.compactMapValues { byID[$0] }
        return DayPlan(outfit: outfit, pieces: pieces, context: context(), isWorn: try isWorn(outfit), degraded: degraded)
    }

    private func isWorn(_ outfit: Outfit) throws -> Bool {
        let records = try items.fetchWearLog(since: calendar.startOfDay(for: now()))
        return records.contains { $0.combination == outfit.combination }
    }

    /// An outfit stays today's outfit while each of its items still exists in its slot.
    private func isStillValid(_ outfit: Outfit, in wardrobe: [ClothingItem]) -> Bool {
        outfit.pieces.allSatisfy { slot, id in
            wardrobe.contains { $0.id == id && $0.category == slot }
        }
    }

    private func startNewDayIfNeeded() {
        let today = calendar.startOfDay(for: now())
        if day != today {
            day = today
            current = nil
            shownToday = []
            fetched = nil
            degraded = []
        }
    }
}
