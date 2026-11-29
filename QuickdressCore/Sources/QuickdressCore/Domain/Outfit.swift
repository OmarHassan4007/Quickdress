import Foundation

public struct Outfit: Identifiable, Hashable, Codable, Sendable {
    public let id: UUID
    public var date: Date
    public var pieces: [Slot: ClothingItem]
    public var recommenderID: String

    public init(id: UUID = UUID(), date: Date, pieces: [Slot: ClothingItem], recommenderID: String) {
        self.id = id
        self.date = date
        self.pieces = pieces
        self.recommenderID = recommenderID
    }

    public var itemIDs: Set<UUID> {
        Set(pieces.values.map(\.id))
    }
}
