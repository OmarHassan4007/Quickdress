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
    /// The outfit saved for the day starting at `day`, or nil if none was saved for that day.
    func fetchSavedDay(for day: Date) throws -> SavedDay?
    /// Keeps `saved` as the current day's outfit. Only the latest day is kept.
    func saveDay(_ saved: SavedDay) throws
}

/// A store that does not keep the day's outfit still works: the engine just makes a new
/// outfit after a relaunch.
public extension ItemStore {
    func fetchSavedDay(for day: Date) throws -> SavedDay? { nil }
    func saveDay(_ saved: SavedDay) throws {}
}
