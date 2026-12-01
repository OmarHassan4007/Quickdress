import Foundation
import SwiftData
import QuickdressCore

@Model
final class WearRecordEntity {
    @Attribute(.unique) var id: UUID
    var date: Date
    /// Stored as strings so the SwiftData model contains only simple persistent values.
    var combinationIDs: [String]

    init(_ record: WearRecord) {
        self.id = record.id
        self.date = record.date
        self.combinationIDs = record.combination.map(\.uuidString).sorted()
    }

    func toDomain() throws -> WearRecord {
        let ids = combinationIDs.compactMap(UUID.init(uuidString:))
        guard ids.count == combinationIDs.count else {
            throw WearRecordEntityError.invalidCombination(recordID: id)
        }
        return WearRecord(
            id: id,
            date: date,
            combination: Set(ids)
        )
    }
}

enum WearRecordEntityError: Error, Equatable {
    case invalidCombination(recordID: UUID)
}
