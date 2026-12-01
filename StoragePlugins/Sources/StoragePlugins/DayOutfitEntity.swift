import Foundation
import SwiftData
import QuickdressCore

/// Today's outfit, kept so it survives a relaunch. The `SavedDay` is stored as JSON so the
/// SwiftData model holds only simple values, as `WearRecordEntity` does.
@Model
final class DayOutfitEntity {
    @Attribute(.unique) var day: Date
    var payload: Data

    init(_ saved: SavedDay) throws {
        self.day = saved.day
        self.payload = try JSONEncoder().encode(saved)
    }

    func toDomain() throws -> SavedDay {
        try JSONDecoder().decode(SavedDay.self, from: payload)
    }
}
