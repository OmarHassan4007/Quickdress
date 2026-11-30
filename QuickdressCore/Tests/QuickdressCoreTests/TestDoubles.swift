import Foundation
import QuickdressCore

enum TestError: Error {
    case saveFailed
}

extension ClothingItem {
    static func sample(_ category: QuickdressCore.Category = .top, _ colour: Palette = .navy) -> ClothingItem {
        ClothingItem(
            category: category,
            colour: colour,
            warmth: 3,
            formality: 2,
            comfort: 4,
            seasons: [.autumn]
        )
    }
}

@MainActor
final class InMemoryItemStore: ItemStore {
    let id = "test.items"
    var stored: [ClothingItem] = []
    var failNextSave = false

    func fetchItems() throws -> [ClothingItem] {
        stored
    }

    func save(_ item: ClothingItem) throws {
        if failNextSave {
            failNextSave = false
            throw TestError.saveFailed
        }
        if let index = stored.firstIndex(where: { $0.id == item.id }) {
            stored[index] = item
        } else {
            stored.append(item)
        }
    }

    func delete(_ item: ClothingItem) throws {
        stored.removeAll { $0.id == item.id }
    }

    var wearLog: [WearRecord] = []

    func fetchWearLog(since date: Date) throws -> [WearRecord] {
        wearLog.filter { $0.date >= date }.sorted { $0.date < $1.date }
    }

    func logWorn(_ outfit: Outfit, on date: Date) throws {
        wearLog.append(WearRecord(date: date, combination: outfit.combination))
    }
}

/// A plug-in with a chosen id and priority, for testing the registry.
final class FakePlugin: Plugin {
    let id: String
    let priority: Int

    init(id: String, priority: Int = 0) {
        self.id = id
        self.priority = priority
    }
}

protocol FakeContract: Plugin {
    var available: Bool { get }
}

final class FakeContractPlugin: FakeContract {
    let id: String
    let priority: Int
    let available: Bool

    init(id: String, priority: Int = 0, available: Bool = true) {
        self.id = id
        self.priority = priority
        self.available = available
    }
}

@MainActor
final class InMemoryPreferencesStore: PreferencesStore {
    let id = "test.preferences"
    var filters = DailyFilters()
    var noRepeatDays = 7
    var aiConsent = false
    var lastForecast: Forecast?
}

/// A weather or calendar source that returns a fixed answer or fails.
final class FakeContextSource: ContextSource {
    let id: String
    let priority: Int
    let facet: ContextFacet
    var available = true
    var result: Result<ContextContribution, Error>

    init(id: String, facet: ContextFacet, priority: Int = 0, result: Result<ContextContribution, Error>) {
        self.id = id
        self.facet = facet
        self.priority = priority
        self.result = result
    }

    func isAvailable() async -> Bool { available }

    func contribute(for date: Date) async throws -> ContextContribution {
        try result.get()
    }
}

/// A recommender that returns a fixed outfit or fails.
final class FakeRecommender: Recommender {
    let id: String
    let priority: Int
    var available = true
    var result: Result<Outfit, Error>

    init(id: String, priority: Int = 0, result: Result<Outfit, Error>) {
        self.id = id
        self.priority = priority
        self.result = result
    }

    func isAvailable(_ environment: RecommenderEnvironment) async -> Bool { available }

    func recommend(_ request: OutfitRequest) async throws -> Outfit {
        try result.get()
    }
}

/// A filter that keeps only the items for which `keep` returns true.
final class FakeFilter: OutfitFilter {
    let id: String
    let priority: Int
    let keep: @Sendable (ClothingItem) -> Bool

    init(id: String, priority: Int = 0, keep: @escaping @Sendable (ClothingItem) -> Bool) {
        self.id = id
        self.priority = priority
        self.keep = keep
    }

    func apply(_ candidates: Candidates, context: DailyContext) -> Candidates {
        candidates.mapValues { $0.filter(keep) }
    }
}

@MainActor
final class InMemoryPhotoStore: PhotoStore {
    let id = "test.photos"
    var photos: [PhotoRef: Data] = [:]

    func savePhoto(_ data: Data) throws -> PhotoRef {
        let ref = UUID().uuidString
        photos[ref] = data
        return ref
    }

    func loadPhoto(_ ref: PhotoRef) -> Data? {
        photos[ref]
    }

    func deletePhoto(_ ref: PhotoRef) {
        photos[ref] = nil
    }
}

@MainActor
final class EventLog {
    private(set) var events: [AppEvent] = []

    init(bus: EventBus) {
        bus.subscribe { [weak self] event in
            self?.events.append(event)
        }
    }
}
