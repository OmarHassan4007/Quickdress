import Foundation

public typealias Slot = Category

public typealias Candidates = [Slot: [ClothingItem]]

public typealias PhotoRef = String

/// The IDs of the items in an outfit. Two outfits are the same combination if they use the same items.
public typealias Combination = Set<UUID>
