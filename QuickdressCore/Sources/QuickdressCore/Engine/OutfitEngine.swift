import Foundation

public enum OutfitEngineError: Error, Equatable, Sendable {
    /// The wardrobe has no item for these slots, so no outfit can be made yet.
    case missing([Slot])
    /// There is no outfit to swap a piece in or to mark as worn.
    case noOutfit
    /// The item belongs to a different slot.
    case wrongSlot(Slot)
    /// No recommender produced a valid outfit.
    case noRecommendation
}

/// Today's outfit and everything the Today screen shows about it.
public struct OutfitPlan: Equatable, Sendable {
    public var outfit: Outfit
    /// The item in each slot of `outfit`.
    public var pieces: [Slot: ClothingItem]
    /// The weather, events and filters the outfit was chosen for.
    public var context: DailyContext
    /// True once the outfit has been logged as worn today (FR-09).
    public var isWorn: Bool
    /// The filters that would have left a slot empty and were skipped, by plug-in id.
    /// "no-repeat" is listed when every combination had been worn recently and the rule was dropped.
    public var relaxations: [String]
    /// The context sources that failed or were unavailable, so the ticket can say which (NFR-03, NFR-07).
    public var degraded: Set<ContextFacet>

    public init(
        outfit: Outfit,
        pieces: [Slot: ClothingItem],
        context: DailyContext,
        isWorn: Bool,
        relaxations: [String] = [],
        degraded: Set<ContextFacet> = []
    ) {
        self.outfit = outfit
        self.pieces = pieces
        self.context = context
        self.isWorn = isWorn
        self.relaxations = relaxations
        self.degraded = degraded
    }
}

/// Produces, keeps and changes the day's outfit (FR-05 to FR-07, FR-09; Design Specification, section 2.2).
///
/// Pipeline: group the items into slots, run every `OutfitFilter` (lowest priority number first),
/// then ask the `Recommender`s from the highest priority down. Every answer is checked, and a
/// recommender that fails, answers wrongly or takes over 1.5 seconds is skipped. The last one
/// (the rule-based recommender) is never timed out, so an outfit always comes back as long as
/// the wardrobe has a top, a bottom and shoes (NFR-03).
///
/// Today's outfit is kept in memory for the day. A new day, a deleted item or a change to the
/// filters makes the next `todaysOutfit()` build a new one.
@MainActor
public final class OutfitEngine {
    /// How long a recommender other than the last one gets to answer.
    public static let defaultRecommenderTimeout: Duration = .milliseconds(1500)
    /// The slots every outfit needs. Outerwear is added when the weather calls for it and the wardrobe has some.
    public static let baseSlots: [Slot] = [.top, .bottom, .shoes]
    /// How far back the wear log is read: the longest no-repeat period.
    private static let wearLogDays = 30

    private let registry: PluginRegistry
    private let items: any ItemStore
    private let preferences: any PreferencesStore
    private let contextBuilder: ContextBuilder
    private let bus: EventBus
    private let calendar: Calendar
    private let now: () -> Date
    private let isOnline: () -> Bool
    private let recommenderTimeout: Duration

    private var day: Date?
    private var current: Outfit?
    private var currentContext: DailyContext?
    /// The context as the sources returned it, before the filters were laid over it.
    private var fetchedContext: DailyContext?
    /// True while `current` was loaded from the store at launch and has not been checked yet.
    private var restoredFromStore = false
    private var relaxations: [String] = []
    /// Combinations already shown today, so asking for a new outfit never repeats one.
    private var shownToday: [Combination] = []
    /// The facets `ContextBuilder` reported as degraded while building the day's context.
    private var degraded: Set<ContextFacet> = []

    public init(
        registry: PluginRegistry,
        items: any ItemStore,
        preferences: any PreferencesStore,
        contextBuilder: ContextBuilder,
        bus: EventBus,
        calendar: Calendar = .current,
        now: @escaping () -> Date = { Date() },
        isOnline: @escaping () -> Bool = { true },
        recommenderTimeout: Duration = OutfitEngine.defaultRecommenderTimeout
    ) {
        self.registry = registry
        self.items = items
        self.preferences = preferences
        self.contextBuilder = contextBuilder
        self.bus = bus
        self.calendar = calendar
        self.now = now
        self.isOnline = isOnline
        self.recommenderTimeout = recommenderTimeout
        bus.subscribe { [weak self] event in
            if case .contextDegraded(let facet) = event {
                self?.degraded.insert(facet)
            }
        }
    }

    // MARK: - Actions

    /// Today's outfit: the one already chosen today, or a new one (FR-05).
    public func todaysOutfit() async throws -> OutfitPlan {
        startNewDayIfNeeded()
        // The sources failed last time (offline, or a permission prompt was still open): ask again.
        let retried = currentContext?.isDegraded == true
        if retried {
            currentContext = nil
            fetchedContext = nil
        }
        let wardrobe = try items.fetchItems()
        // Changed filters mean a new outfit (FR-10). Fresh weather keeps it unless it now needs
        // different slots (a coat, or no longer a coat), and a worn outfit is always kept.
        let filtersUnchanged = currentContext.map { $0.filters == preferences.filters } ?? false
        // An outfit restored at launch has no context yet, so it is checked against the fresh one.
        let restored = restoredFromStore
        restoredFromStore = false
        if let current, retried || restored || filtersUnchanged, isStillValid(current, in: wardrobe) {
            let context = await resolvedContext()
            let sameSlots = Set(current.pieces.keys) == Set(slots(for: wardrobe, context: context))
            if sameSlots || (try isWorn(current)) {
                return try plan(for: current, context: context, wardrobe: wardrobe)
            }
        }
        return try await generate(from: wardrobe, excludingShown: false)
    }

    /// A different whole outfit, not one already shown today (FR-07).
    /// If every combination has been shown, the day's list starts again.
    public func anotherOutfit() async throws -> OutfitPlan {
        startNewDayIfNeeded()
        return try await generate(from: try items.fetchItems(), excludingShown: true)
    }

    /// Chooses today's outfit again from scratch, after the daily filters changed (FR-10).
    public func regeneratedOutfit() async throws -> OutfitPlan {
        startNewDayIfNeeded()
        current = nil
        shownToday = []
        return try await generate(from: try items.fetchItems(), excludingShown: false)
    }

    /// Other items for one slot, best first, keeping the rest of the outfit (FR-06).
    public func alternatives(for slot: Slot) async throws -> [ClothingItem] {
        guard let current, let context = currentContext else { throw OutfitEngineError.noOutfit }
        guard let provider = registry.plugins(AlternativesProvider.self).first else { return [] }
        let wardrobe = try items.fetchItems()
        let slots = Array(current.pieces.keys)
        let (candidates, _) = applyFilters(to: wardrobe, slots: slots, context: context)
        let history = try wearHistory()
        let request = OutfitRequest(
            candidates: candidates,
            requiredSlots: slots,
            context: context,
            targetWarmth: context.targetWarmth,
            excluded: history.noRepeat,
            lastWorn: history.lastWorn
        )
        return provider.alternatives(for: slot, in: current, request: request)
    }

    /// Puts `item` in `slot` and returns the changed outfit (FR-06).
    public func replace(_ slot: Slot, with item: ClothingItem) async throws -> OutfitPlan {
        guard var outfit = current, let context = currentContext else { throw OutfitEngineError.noOutfit }
        guard item.category == slot else { throw OutfitEngineError.wrongSlot(slot) }
        outfit.pieces[slot] = item.id
        current = outfit
        shownToday.append(outfit.combination)
        persist()
        return try plan(for: outfit, context: context, wardrobe: try items.fetchItems())
    }

    /// Logs today's outfit as worn (FR-09). Doing it twice logs it once.
    public func wearCurrentOutfit() async throws -> OutfitPlan {
        guard let current, let context = currentContext else { throw OutfitEngineError.noOutfit }
        if try !isWorn(current) {
            try items.logWorn(current, on: now())
            bus.publish(.outfitWorn(id: current.id))
        }
        return try plan(for: current, context: context, wardrobe: try items.fetchItems())
    }

    // MARK: - Pipeline

    private func generate(from wardrobe: [ClothingItem], excludingShown: Bool) async throws -> OutfitPlan {
        let context = await resolvedContext()

        let missing = Self.baseSlots.filter { slot in !wardrobe.contains { $0.category == slot } }
        guard missing.isEmpty else { throw OutfitEngineError.missing(missing) }

        let slots = slots(for: wardrobe, context: context)

        let (candidates, relaxedFilters) = applyFilters(to: wardrobe, slots: slots, context: context)
        let history = try wearHistory()

        // Drop the rules one at a time rather than fail: first "not shown today", then "not worn recently".
        var attempts: [(excludeShown: Bool, excludeWorn: Bool)] = [(false, true), (false, false)]
        if excludingShown {
            attempts.insert((true, true), at: 0)
        }

        for attempt in attempts {
            var excluded: [Combination] = attempt.excludeWorn ? history.noRepeat : []
            if attempt.excludeShown {
                excluded += shownToday
            }
            let request = OutfitRequest(
                candidates: candidates,
                requiredSlots: slots,
                context: context,
                targetWarmth: context.targetWarmth,
                excluded: excluded,
                lastWorn: history.lastWorn
            )
            guard let outfit = await recommend(request) else { continue }

            current = outfit
            restoredFromStore = false
            shownToday.append(outfit.combination)
            persist()
            relaxations = relaxedFilters + (attempt.excludeWorn ? [] : ["no-repeat"])
            bus.publish(.outfitGenerated(id: outfit.id))
            return try plan(for: outfit, context: context, wardrobe: wardrobe)
        }
        throw OutfitEngineError.noRecommendation
    }

    /// Runs every filter in order. A filter that would empty a slot is skipped for that slot.
    private func applyFilters(
        to wardrobe: [ClothingItem],
        slots: [Slot],
        context: DailyContext
    ) -> (candidates: Candidates, relaxed: [String]) {
        let wanted = Set(slots)
        var candidates = Dictionary(grouping: wardrobe.filter { wanted.contains($0.category) }, by: \.category)
        var relaxed: [String] = []

        for filter in registry.plugins(OutfitFilter.self, order: .lowestFirst) {
            let result = filter.apply(candidates, context: context)
            var next = candidates
            var skipped = false
            for slot in slots {
                let kept = result[slot] ?? []
                if kept.isEmpty {
                    skipped = skipped || !(candidates[slot] ?? []).isEmpty
                } else {
                    next[slot] = kept
                }
            }
            if skipped {
                relaxed.append(filter.id)
            }
            candidates = next
        }
        return (candidates, relaxed)
    }

    /// The first valid answer from the recommenders, highest priority first.
    private func recommend(_ request: OutfitRequest) async -> Outfit? {
        let environment = RecommenderEnvironment(isOnline: isOnline(), aiConsent: preferences.aiConsent)
        let recommenders = await registry.available(Recommender.self) { await $0.isAvailable(environment) }
        for (index, recommender) in recommenders.enumerated() {
            let answer: Outfit?
            if index == recommenders.count - 1 {
                answer = try? await recommender.recommend(request)
            } else {
                answer = await ask(recommender, request)
            }
            if let answer, Self.isValid(answer, for: request) {
                return answer
            }
        }
        return nil
    }

    /// The recommender's answer, or nil if it fails or takes longer than the limit.
    private func ask(_ recommender: any Recommender, _ request: OutfitRequest) async -> Outfit? {
        let limit = recommenderTimeout
        return await withTaskGroup(of: Outfit?.self) { group in
            group.addTask { try? await recommender.recommend(request) }
            group.addTask {
                try? await Task.sleep(for: limit)
                return nil
            }
            let first = await group.next() ?? nil
            group.cancelAll()
            return first
        }
    }

    /// Every needed slot has exactly one item, each from the candidates, and the combination is not excluded.
    static func isValid(_ outfit: Outfit, for request: OutfitRequest) -> Bool {
        guard Set(outfit.pieces.keys) == Set(request.requiredSlots) else { return false }
        for (slot, id) in outfit.pieces {
            guard request.candidates[slot]?.contains(where: { $0.id == id }) == true else { return false }
        }
        return !request.excluded.contains(outfit.combination)
    }

    // MARK: - Context, wear log and today's state

    /// Top, bottom and shoes, plus outerwear when the weather calls for it and the wardrobe has some.
    private func slots(for wardrobe: [ClothingItem], context: DailyContext) -> [Slot] {
        var slots = Self.baseSlots
        if context.needsOuterwear && wardrobe.contains(where: { $0.category == .outerwear }) {
            slots.append(.outerwear)
        }
        return slots
    }

    /// Today's weather and events are fetched once a day. When only the filters change, they are
    /// laid over the fetched context again, so the weather is not fetched a second time.
    private func resolvedContext() async -> DailyContext {
        let filters = preferences.filters
        if let currentContext, currentContext.filters == filters {
            return currentContext
        }
        var context: DailyContext
        if let fetchedContext {
            context = fetchedContext
        } else {
            degraded = []
            context = await contextBuilder.buildContext(for: now())
            fetchedContext = context
        }
        context.filters = filters
        context.formality = ContextBuilder.formality(of: context.events, filters: filters)
        currentContext = context
        return context
    }

    private func wearHistory() throws -> (noRepeat: [Combination], lastWorn: [UUID: Date]) {
        let today = calendar.startOfDay(for: now())
        let since = calendar.date(byAdding: .day, value: -Self.wearLogDays, to: today) ?? today
        let log = try items.fetchWearLog(since: since)

        let days = min(max(preferences.noRepeatDays, 0), Self.wearLogDays)
        var noRepeat: [Combination] = []
        if days > 0 {
            let start = calendar.date(byAdding: .day, value: -days, to: today) ?? today
            noRepeat = log.filter { $0.date >= start }.map(\.combination)
        }

        var lastWorn: [UUID: Date] = [:]
        for record in log {
            for id in record.combination {
                lastWorn[id] = max(lastWorn[id] ?? record.date, record.date)
            }
        }
        return (noRepeat, lastWorn)
    }

    private func plan(for outfit: Outfit, context: DailyContext, wardrobe: [ClothingItem]) throws -> OutfitPlan {
        let byID = Dictionary(wardrobe.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return OutfitPlan(
            outfit: outfit,
            pieces: outfit.pieces.compactMapValues { byID[$0] },
            context: context,
            isWorn: try isWorn(outfit),
            relaxations: relaxations,
            degraded: degraded
        )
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
            currentContext = nil
            fetchedContext = nil
            degraded = []
            shownToday = []
            relaxations = []
            restoredFromStore = false
            restoreSavedDay(for: today)
        }
    }

    /// Picks up the outfit saved before the app was closed. It is used only for the same day,
    /// and only if it was chosen under today's filters or has already been worn.
    private func restoreSavedDay(for today: Date) {
        guard let saved = try? items.fetchSavedDay(for: today), saved.day == today else { return }
        guard saved.filters == preferences.filters || ((try? isWorn(saved.outfit)) == true) else { return }
        current = saved.outfit
        shownToday = saved.shown
        restoredFromStore = true
    }

    /// Saves today's outfit so it survives a relaunch. A failure is not fatal: the outfit is
    /// still on screen, and the next launch simply makes a new one.
    private func persist() {
        guard let current, let day else { return }
        let filters = currentContext?.filters ?? preferences.filters
        try? items.saveDay(SavedDay(day: day, outfit: current, shown: shownToday, filters: filters))
    }
}
