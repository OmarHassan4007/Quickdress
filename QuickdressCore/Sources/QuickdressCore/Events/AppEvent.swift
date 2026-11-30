import Foundation

public enum AppEvent: Equatable, Sendable {
    case itemSaved(id: UUID)
    case itemDeleted(id: UUID)
    case outfitGenerated(id: UUID)
    case outfitWorn(id: UUID)
    /// A context source failed or timed out and a saved or default value was used instead.
    case contextDegraded(facet: ContextFacet)
    case consentChanged(isOn: Bool)
}
