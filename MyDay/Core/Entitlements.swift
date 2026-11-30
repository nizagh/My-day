import Foundation

/// Fonctions réservées à l'offre Premium (prévue, pas encore payante).
enum PremiumFeature: String, CaseIterable, Sendable {
    case advancedAdaptiveScheduling
    case smartRecommendations
    case advancedStatistics
    case planningProfiles
    case aiAssistedPlanning
    case advancedWidgets
}

/// Dit ce qui est débloqué. StoreKit 2 sera branché plus tard derrière ce protocole,
/// sans toucher aux écrans : ils demandent seulement `isUnlocked(_:)`.
protocol Entitlements: Sendable {
    func isUnlocked(_ feature: PremiumFeature) -> Bool
}

/// Première phase : aucun paiement, tout est ouvert.
struct AllUnlockedEntitlements: Entitlements {
    func isUnlocked(_ feature: PremiumFeature) -> Bool { true }
}
