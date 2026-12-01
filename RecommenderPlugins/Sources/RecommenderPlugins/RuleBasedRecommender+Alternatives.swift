import QuickdressCore

/// Lets `OutfitEngine` find the rule-based ranking for swaps through the registry (FR-06).
/// `alternatives(for:in:request:)` is already defined on `RuleBasedRecommender`.
extension RuleBasedRecommender: AlternativesProvider {}
