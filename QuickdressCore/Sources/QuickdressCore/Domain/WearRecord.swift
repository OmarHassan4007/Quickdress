import Foundation

/// The entry written when the user marks an outfit as worn (FR-09).
public struct WearRecord: Identifiable, Equatable, Codable, Sendable {
    public let id: UUID
    public var date: Date
    public var combination: Combination

    public init(id: UUID = UUID(), date: Date, combination: Combination) {
        self.id = id
        self.date = date
        self.combination = combination
    }
}
