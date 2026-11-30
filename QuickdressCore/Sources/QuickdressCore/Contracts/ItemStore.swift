import Foundation

@MainActor
public protocol ItemStore: Plugin {
    func fetchItems() throws -> [ClothingItem]
    func save(_ item: ClothingItem) throws
    func delete(_ item: ClothingItem) throws
    /// Wear records from `date` until now, oldest first (FR-09).
    func fetchWearLog(since date: Date) throws -> [WearRecord]
    /// Writes a record that `outfit` was worn on `date`.
    func logWorn(_ outfit: Outfit, on date: Date) throws
}
