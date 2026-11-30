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
            for: ItemRecord.self,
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

    // TODO(Sprint 2, wear log owner): replace this in-memory stand-in with a SwiftData
    // record so the wear log survives a relaunch (FR-09, NFR-06).
    private var wearLog: [WearRecord] = []

    public func fetchWearLog(since date: Date) throws -> [WearRecord] {
        wearLog.filter { $0.date >= date }.sorted { $0.date < $1.date }
    }

    public func logWorn(_ outfit: Outfit, on date: Date) throws {
        wearLog.append(WearRecord(date: date, combination: outfit.combination))
    }

    private func record(for itemID: UUID) throws -> ItemRecord? {
        var descriptor = FetchDescriptor<ItemRecord>(predicate: #Predicate { $0.id == itemID })
        descriptor.fetchLimit = 1
        return try context.fetch(descriptor).first
    }
}
