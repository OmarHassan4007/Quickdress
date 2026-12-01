import Foundation
import SwiftData
import QuickdressCore

@MainActor
public final class SwiftDataItemStore: ItemStore {
    public let id = "storage.swiftdata"
    private let container: ModelContainer
    private let context: ModelContext

    public init(container: ModelContainer) {
        self.container = container
        self.context = container.mainContext
    }

    public static func makeContainer(inMemory: Bool = false) throws -> ModelContainer {
        try ModelContainer(
            for: ItemRecord.self, WearRecordEntity.self, DayOutfitEntity.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: inMemory)
        )
    }

    public func fetchItems() throws -> [ClothingItem] {
        let descriptor = FetchDescriptor<ItemRecord>(sortBy: [SortDescriptor(\.createdAt)])
        return try context.fetch(descriptor).map { try $0.toDomain() }
    }

    public func save(_ item: ClothingItem) throws {
        if let record = try record(for: item.id) {
            record.update(from: item)
        } else {
            context.insert(ItemRecord(item))
        }
        try context.save()
    }

    public func delete(_ item: ClothingItem) throws {
        guard let record = try record(for: item.id) else { return }
        context.delete(record)
        try context.save()
    }

    /// Returns wear records on or after `date`, oldest first (FR-09).
    public func fetchWearLog(since date: Date) throws -> [WearRecord] {
        let descriptor = FetchDescriptor<WearRecordEntity>(
            predicate: #Predicate { $0.date >= date },
            sortBy: [SortDescriptor(\.date)]
        )
        return try context.fetch(descriptor).map { try $0.toDomain() }
    }

    /// Persists the combination of item IDs that made up the worn outfit (FR-09, NFR-06).
    public func logWorn(_ outfit: Outfit, on date: Date) throws {
        let record = WearRecord(date: date, combination: outfit.combination)
        context.insert(WearRecordEntity(record))
        try context.save()
    }

    /// The outfit saved for the day starting at `day`. An unreadable record counts as none.
    public func fetchSavedDay(for day: Date) throws -> SavedDay? {
        var descriptor = FetchDescriptor<DayOutfitEntity>(predicate: #Predicate { $0.day == day })
        descriptor.fetchLimit = 1
        return try? context.fetch(descriptor).first?.toDomain()
    }

    /// Replaces the saved day: only the latest outfit is kept.
    public func saveDay(_ saved: SavedDay) throws {
        for old in try context.fetch(FetchDescriptor<DayOutfitEntity>()) {
            context.delete(old)
        }
        context.insert(try DayOutfitEntity(saved))
        try context.save()
    }

    private func record(for itemID: UUID) throws -> ItemRecord? {
        var descriptor = FetchDescriptor<ItemRecord>(predicate: #Predicate { $0.id == itemID })
        descriptor.fetchLimit = 1
        return try context.fetch(descriptor).first
    }
}
