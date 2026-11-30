import Foundation

/// One item per slot, for one day (FR-05). Holds item IDs, not items, so a saved
/// outfit stays small and never goes stale when an item is edited.
public struct Outfit: Identifiable, Equatable, Codable, Sendable {
    public let id: UUID
    public var date: Date
    public var pieces: [Slot: UUID]

    public init(id: UUID = UUID(), date: Date, pieces: [Slot: UUID]) {
        self.id = id
        self.date = date
        self.pieces = pieces
    }

    /// The set of items, used to compare outfits and to check the no-repeat rule.
    public var combination: Combination { Set(pieces.values) }
}
