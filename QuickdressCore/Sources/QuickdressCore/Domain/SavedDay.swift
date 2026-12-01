import Foundation

/// The day's outfit as it is kept between launches (FR-05: today's outfit survives a relaunch).
/// Only the item IDs and the choices that led to the outfit are saved. The weather is not: the
/// engine fetches it again, and keeps the outfit unless the new weather needs different slots.
public struct SavedDay: Equatable, Codable, Sendable {
    /// The start of the day this outfit is for.
    public var day: Date
    public var outfit: Outfit
    /// Combinations already shown today, so New outfit still never repeats one after a relaunch.
    public var shown: [Combination]
    /// The filters the outfit was chosen under. A different set at launch means a new outfit (FR-10).
    public var filters: DailyFilters

    public init(day: Date, outfit: Outfit, shown: [Combination], filters: DailyFilters) {
        self.day = day
        self.outfit = outfit
        self.shown = shown
        self.filters = filters
    }
}
