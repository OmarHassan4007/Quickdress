import Foundation

/// One stage of the filter pipeline (Design Specification, Table 5).
/// Every registered filter runs, lowest priority number first. A filter may return fewer
/// items per slot; if it would empty a slot, `OutfitEngine` keeps that slot as it was.
public protocol OutfitFilter: Plugin {
    func apply(_ candidates: Candidates, context: DailyContext) -> Candidates
}
