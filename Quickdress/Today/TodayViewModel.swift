import Foundation
import Observation
import QuickdressCore

/// The Today screen's state: today's outfit, the swap sheet, and the actions on it.
/// It only talks to `TodayEngine`, so it never knows which engine or recommender answered (NFR-08).
@MainActor
@Observable
final class TodayViewModel {
    enum State: Equatable {
        case loading
        case ready(DayPlan)
        /// The wardrobe has nothing for these slots yet: show the Add item prompt.
        case needsItems([Slot])
        case failed
    }

    /// The other items offered for one slot.
    struct SwapChoice: Identifiable, Equatable {
        let slot: Slot
        let options: [ClothingItem]
        var id: Slot { slot }
    }

    /// The order pieces are laid out and read in.
    static let slotOrder: [Slot] = [.outerwear, .top, .bottom, .shoes, .accessory]

    private(set) var state: State = .loading
    /// Set while an action is running, so the buttons can't be tapped twice.
    private(set) var isBusy = false
    /// Drives the swap sheet.
    var swapChoice: SwapChoice?
    /// A one-off note, such as when New outfit had nothing different to offer.
    private(set) var notice: String?

    @ObservationIgnored private let engine: any TodayEngine
    @ObservationIgnored private let manager: WardrobeManager
    @ObservationIgnored private var photoCache: [UUID: Data] = [:]

    init(engine: any TodayEngine, manager: WardrobeManager, bus: EventBus) {
        self.engine = engine
        self.manager = manager
        bus.subscribe { [weak self] event in
            self?.handle(event)
        }
    }

    var plan: DayPlan? {
        if case .ready(let plan) = state { return plan }
        return nil
    }

    var ticket: DayTicket? {
        plan.map { DayTicket(context: $0.context, degraded: $0.degraded) }
    }

    /// Today's pieces in layout order.
    var pieces: [(slot: Slot, item: ClothingItem)] {
        guard let plan else { return [] }
        return Self.slotOrder.compactMap { slot in plan.pieces[slot].map { (slot, $0) } }
    }

    func load() async {
        await run { try await self.engine.today() }
    }

    func newOutfit() async {
        let previous = plan?.outfit.combination
        await run { try await self.engine.newOutfit() }
        if let previous, plan?.outfit.combination == previous {
            notice = String(localized: "That's the only outfit your wardrobe makes today. Check in more pieces for more choice.")
        }
    }

    /// After the daily filters change: choose again, unless today's outfit is already worn,
    /// in which case only the ticket is refreshed.
    func filtersChanged() async {
        if plan?.isWorn == true {
            await load()
        } else {
            await run { try await self.engine.regenerate() }
        }
    }

    func showAlternatives(for slot: Slot) async {
        guard !isBusy, plan?.isWorn == false else { return }
        do {
            let options = try await engine.alternatives(for: slot)
            swapChoice = SwapChoice(slot: slot, options: options)
        } catch {
            swapChoice = SwapChoice(slot: slot, options: [])
        }
    }

    func choose(_ item: ClothingItem, for slot: Slot) async {
        swapChoice = nil
        await run { try await self.engine.swap(slot, to: item) }
    }

    func wearThis() async {
        await run { try await self.engine.markWorn() }
    }

    func photo(for item: ClothingItem) -> Data? {
        if let cached = photoCache[item.id] {
            return cached
        }
        guard let data = manager.photo(for: item) else { return nil }
        photoCache[item.id] = data
        return data
    }

    // MARK: - Internals

    private func run(_ action: @escaping () async throws -> DayPlan) async {
        guard !isBusy else { return }
        isBusy = true
        notice = nil
        defer { isBusy = false }
        do {
            state = .ready(try await action())
        } catch TodayEngineError.missing(let slots) {
            state = .needsItems(slots)
        } catch {
            state = .failed
        }
    }

    private func handle(_ event: AppEvent) {
        switch event {
        case .itemSaved(let id), .itemDeleted(let id):
            photoCache[id] = nil
            Task { await load() }
        case .outfitGenerated, .outfitWorn, .contextDegraded, .consentChanged:
            break
        }
    }
}
